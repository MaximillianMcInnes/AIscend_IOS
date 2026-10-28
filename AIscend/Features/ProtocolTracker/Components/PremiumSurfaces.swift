//
//  PremiumSurfaces.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerHeroCard<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: Content

    init(accent: Color = ProtocolTrackerTheme.accentBlue, @ViewBuilder content: () -> Content) {
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusLarge, style: .continuous)
                    .fill(ProtocolTrackerTheme.card.opacity(0.94))
                    .overlay(
                        LinearGradient(
                            colors: [
                                accent.opacity(0.24),
                                ProtocolTrackerTheme.accentPurple.opacity(0.10),
                                Color.white.opacity(0.035),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .clipShape(RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusLarge, style: .continuous))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusLarge, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.16), accent.opacity(0.32), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: accent.opacity(0.10), radius: 28, x: 0, y: 18)
    }
}

struct ProtocolTrackerEmptyStateCard: View {
    let title: String
    let message: String
    let symbol: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(ProtocolTrackerTheme.accentBlue.opacity(0.12)))

                Text(title)
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                Text(message)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let actionTitle, let action {
                    Button(action: action) {
                        Text(actionTitle)
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.18)))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ProtocolTrackerSafetyCard: View {
    var title = "Safety Watch"
    var bodyText = "Educational reference only - not medical advice. AIscend does not recommend, prescribe, or validate compound use. Speak to a qualified medical professional before using any compound."

    var body: some View {
        ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.warning) {
            VStack(alignment: .leading, spacing: 10) {
                Label(title, systemImage: "cross.case.fill")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.warning)

                Text(bodyText)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ProtocolTrackerSkeletonRows: View {
    var count = 3
    @State private var phase = false

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { index in
                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        skeletonLine(width: index == 0 ? 0.62 : 0.48, height: 16)
                        skeletonLine(width: 0.92, height: 11)
                        HStack {
                            skeletonLine(width: 0.24, height: 10)
                            skeletonLine(width: 0.28, height: 10)
                            Spacer()
                        }
                    }
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                phase = true
            }
        }
    }

    private func skeletonLine(width: CGFloat, height: CGFloat) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(phase ? 0.10 : 0.045),
                            ProtocolTrackerTheme.accentBlue.opacity(phase ? 0.12 : 0.05),
                            Color.white.opacity(phase ? 0.05 : 0.09)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: proxy.size.width * width, height: height)
        }
        .frame(height: height)
    }
}

struct ProtocolTrackerProgressBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.075))
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.78), ProtocolTrackerTheme.accentPurple.opacity(0.82)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 8)
    }
}
