//
//  AIscendChatComposer.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI

struct AIscendChatComposer: View {
    @Binding var text: String

    let isSending: Bool
    let isDisabled: Bool
    let focusBinding: FocusState<Bool>.Binding
    let onSend: () -> Void

    private var sendDisabled: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isDisabled
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.small) {
            TextField("Ask Cendi anything…", text: $text, axis: .vertical)
                .focused(focusBinding)
                .font(AIscendTheme.Typography.input)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .tint(AIscendTheme.Colors.accentGlow)
                .lineLimit(1...6)
                .submitLabel(.send)
                .onSubmit(onSend)
                .textInputAutocapitalization(.sentences)
                .padding(.leading, 16)
                .padding(.vertical, 12)

            Button(action: onSend) {
                ZStack {
                    Circle()
                        .fill(sendDisabled ? AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight) : AnyShapeStyle(AIscendChatPalette.userBubble))

                    if isSending {
                        SwiftUI.ProgressView()
                            .tint(AIscendTheme.Colors.textPrimary)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(sendDisabled ? AIscendTheme.Colors.textMuted : .white)
                    }
                }
                .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .disabled(sendDisabled)
            .padding(5)
            .accessibilityLabel("Send")
            .animation(.easeOut(duration: 0.15), value: sendDisabled)
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AIscendTheme.Colors.secondaryBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(focusBinding.wrappedValue ? AIscendTheme.Colors.accentGlow.opacity(0.45) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}
