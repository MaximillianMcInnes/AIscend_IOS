//
//  AIscendChatMessageBubble.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

/// The coach's avatar: a gradient orb that breathes while a reply is coming.
struct AIscendCoachAvatar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat
    let isThinking: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isThinking || reduceMotion)) { timeline in
            let pulse = isThinking && !reduceMotion
                ? (sin(timeline.date.timeIntervalSinceReferenceDate * 4) + 1) / 2
                : 0
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.35 + 0.4 * pulse), radius: 6 + 8 * pulse)
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.white)
                    .scaleEffect(1 + 0.08 * pulse)
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}

struct AIscendChatMessageBubble: View {
    let message: AIscendChatMessage
    let onCopy: () -> Void

    @State private var copied = false

    private var isAssistant: Bool {
        message.sender == .bot
    }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            if !isAssistant {
                Spacer(minLength: 48)
            } else {
                AIscendCoachAvatar(size: 30, isThinking: false)
            }

            VStack(alignment: isAssistant ? .leading : .trailing, spacing: AIscendTheme.Spacing.xSmall) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    if isAssistant {
                        AIscendChatMarkdownText(
                            text: AIscendChatAnswerCleaner.clean(message.text),
                            color: AIscendTheme.Colors.textPrimary
                        )
                    } else {
                        Text(message.text)
                            .font(.system(size: 16))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.medium)
                .frame(maxWidth: 320, alignment: .leading)
                .background(bubbleBackground)
                .overlay(bubbleBorder)
                .shadow(color: bubbleShadow, radius: 18, x: 0, y: 12)

                if isAssistant {
                    Button {
                        UIPasteboard.general.string = AIscendChatAnswerCleaner.clean(message.text)
                        copied = true
                        onCopy()
                        AIscendHaptics.selection()
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_100_000_000)
                            copied = false
                        }
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 6)
                    .accessibilityLabel("Copy reply")
                }
            }

            if isAssistant {
                Spacer(minLength: 24)
            }
        }
        .frame(maxWidth: .infinity, alignment: isAssistant ? .leading : .trailing)
    }

    @ViewBuilder
    private var bubbleBackground: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(isAssistant ? AIscendChatPalette.assistantBubble : AIscendChatPalette.userBubble)
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isAssistant ? 0.05 : 0.12),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .center
                        )
                    )
            )
    }

    @ViewBuilder
    private var bubbleBorder: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .stroke(
                isAssistant
                ? AIscendChatPalette.surfaceBorder
                : LinearGradient(
                    colors: [
                        Color.white.opacity(0.16),
                        AIscendTheme.Colors.accentGlow.opacity(0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
    }

    private var bubbleShadow: Color {
        isAssistant
        ? Color.black.opacity(0.22)
        : AIscendTheme.Colors.accentPrimary.opacity(0.22)
    }
}
