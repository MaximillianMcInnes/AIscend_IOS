//
//  GlassCard.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerGlassCard<Content: View>: View {
    let padding: CGFloat
    @ViewBuilder let content: Content

    init(padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusMedium, style: .continuous)
                    .fill(ProtocolTrackerTheme.card.opacity(0.96))
                    .overlay(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.055),
                                .clear,
                                ProtocolTrackerTheme.accentBlue.opacity(0.04)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .clipShape(RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusMedium, style: .continuous))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusMedium, style: .continuous)
                    .stroke(ProtocolTrackerTheme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.32), radius: 22, x: 0, y: 14)
    }
}
