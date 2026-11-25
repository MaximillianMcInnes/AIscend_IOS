//
//  AIscendChatMessageBubble.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

/// Cendi's still face beside each reply. One Canvas draw, no timeline, so a long
/// thread doesn't run dozens of idle animations; the live Cendi sits in the header.
struct AIscendChatCendiAvatar: View {
    var size: CGFloat = 28

    var body: some View {
        CendiStill(mood: .happy, size: size, outfit: .chat)
    }
}

/// Equatable on the message alone so a streaming reply only re-renders its own bubble.
struct AIscendChatMessageBubble: View, Equatable {
    let message: AIscendChatMessage
    var visibleBlockCount: Int?
    let onCopy: () -> Void

    @State private var copied = false
    @State private var copyResetTask: Task<Void, Never>?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message && lhs.visibleBlockCount == rhs.visibleBlockCount
    }

    private var isAssistant: Bool {
        message.sender == .bot
    }

    var body: some View {
        if isAssistant {
            assistantRow
        } else {
            userRow
        }
    }

    private var userRow: some View {
        Text(message.text)
            .font(.system(size: 16))
            .foregroundStyle(.white)
            .lineSpacing(3)
            .textSelection(.enabled)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous)
                    .fill(AIscendChatPalette.userBubble)
            )
            .frame(maxWidth: 300, alignment: .trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 40)
    }

    private var assistantRow: some View {
        HStack(alignment: .top, spacing: 10) {
            AIscendChatCendiAvatar()
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                AIscendChatMarkdownText(text: message.text, visibleBlockCount: visibleBlockCount ?? .max)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
                            .fill(AIscendChatPalette.assistantBubble)
                    )
                    .overlay(
                        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.14), lineWidth: 1)
                    )

                if !message.text.isEmpty, visibleBlockCount == nil {
                    copyButton
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 12)
        .onDisappear { copyResetTask?.cancel() }
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = AIscendChatAnswerCleaner.clean(message.text)
            copied = true
            onCopy()
            AIscendHaptics.selection()
            copyResetTask?.cancel()
            copyResetTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled else { return }
                copied = false
            }
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .contentTransition(.opacity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 6)
        .accessibilityLabel("Copy reply")
    }
}
