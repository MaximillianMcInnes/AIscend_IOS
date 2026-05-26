//
//  AIscendLaunchLoadingView.swift
//  AIscend
//
//  Created by Codex on 5/8/26.
//

import SwiftUI

struct AIscendLaunchLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didAppear = false
    @State private var glowPulse = false
    @State private var orbitRotation: Double = 0
    @State private var progress: CGFloat = 0.12
    @State private var shimmerOffset: CGFloat = -0.34
    @State private var activeStep: LaunchStatusStep = .vault

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let shortSide = min(size.width, size.height)
            let contentWidth = min(max(size.width - AIscendTheme.Spacing.screenInset * 2, 268), 386)
            let stageSize = min(max(shortSide * 0.38, 156), 216)
            let isCompactHeight = size.height < 660
            let showsFooter = size.height >= 900

            ZStack {
                AIscendLaunchBackground(
                    pulse: glowPulse,
                    rotation: orbitRotation,
                    reduceMotion: reduceMotion
                )

                VStack(spacing: isCompactHeight ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.large) {
                    Spacer(minLength: AIscendTheme.Spacing.large)

                    VStack(spacing: isCompactHeight ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.large) {
                        AIscendLaunchMarkStage(
                            size: stageSize,
                            didAppear: didAppear,
                            glowPulse: glowPulse,
                            orbitRotation: orbitRotation,
                            reduceMotion: reduceMotion
                        )

                        AIscendLaunchTitleBlock()
                            .opacity(didAppear ? 1 : 0)
                            .offset(y: didAppear ? 0 : 10)

                        AIscendLaunchProgressStrip(
                            progress: progress,
                            shimmerOffset: shimmerOffset,
                            activeStep: activeStep,
                            reduceMotion: reduceMotion
                        )
                        .opacity(didAppear ? 1 : 0)
                        .offset(y: didAppear ? 0 : 12)

                        if !isCompactHeight {
                            AIscendLaunchStatusRail(activeStep: activeStep)
                                .opacity(didAppear ? 1 : 0)
                                .offset(y: didAppear ? 0 : 10)
                        }
                    }
                    .frame(width: contentWidth)

                    Spacer(minLength: AIscendTheme.Spacing.large)

                    if showsFooter {
                        AIscendLaunchFooter()
                            .frame(width: contentWidth)
                            .opacity(didAppear ? 0.92 : 0)
                            .offset(y: didAppear ? 0 : 8)
                    }
                }
                .frame(width: size.width, height: size.height)
                .padding(.top, proxy.safeAreaInsets.top + AIscendTheme.Spacing.medium)
                .padding(.bottom, proxy.safeAreaInsets.bottom + AIscendTheme.Spacing.medium)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("AIscend is opening your private analysis workspace")
        .onAppear(perform: startAnimation)
        .task(id: didAppear) {
            await cycleStatusSteps()
        }
    }

    private func startAnimation() {
        guard !didAppear else {
            return
        }

        if reduceMotion {
            didAppear = true
            progress = 0.9
            shimmerOffset = 0.7
            activeStep = .dashboard
            return
        }

        withAnimation(.spring(response: 0.68, dampingFraction: 0.84)) {
            didAppear = true
        }

        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
            glowPulse = true
        }

        withAnimation(.linear(duration: 3.2).repeatForever(autoreverses: false)) {
            orbitRotation = 360
        }

        withAnimation(.easeOut(duration: 1.55).delay(0.12)) {
            progress = 0.92
        }

        withAnimation(.linear(duration: 1.55).repeatForever(autoreverses: false)) {
            shimmerOffset = 1.08
        }
    }

    @MainActor
    private func cycleStatusSteps() async {
        guard didAppear, !reduceMotion else {
            return
        }

        let steps = LaunchStatusStep.allCases
        for index in 1..<8 {
            try? await Task.sleep(nanoseconds: 520_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                activeStep = steps[index % steps.count]
            }
        }
    }
}

private enum LaunchStatusStep: Int, CaseIterable, Identifiable {
    case vault
    case session
    case dashboard

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .vault:
            "Local vault"
        case .session:
            "Secure session"
        case .dashboard:
            "Dashboard warmup"
        }
    }

    var detail: String {
        switch self {
        case .vault:
            "Restoring private device state"
        case .session:
            "Checking sign-in handoff"
        case .dashboard:
            "Preparing your workspace"
        }
    }

    var symbol: String {
        switch self {
        case .vault:
            "lock.shield.fill"
        case .session:
            "person.crop.circle.badge.checkmark"
        case .dashboard:
            "sparkles"
        }
    }
}

private struct AIscendLaunchBackground: View {
    let pulse: Bool
    let rotation: Double
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            AIscendBackdrop()

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentPrimary.opacity(pulse && !reduceMotion ? 0.24 : 0.16),
                    AIscendTheme.Colors.accentDeep.opacity(0.14),
                    .clear
                ],
                center: .center,
                startRadius: 0,
                endRadius: 360
            )

            AngularGradient(
                colors: [
                    .clear,
                    AIscendTheme.Colors.accentCyan.opacity(0.12),
                    .clear,
                    AIscendTheme.Colors.accentGlow.opacity(0.14),
                    .clear
                ],
                center: .center
            )
            .rotationEffect(.degrees(reduceMotion ? 0 : rotation * 0.25))
            .blur(radius: 34)
            .opacity(0.72)

            LinearGradient(
                colors: [
                    Color.black.opacity(0.20),
                    .clear,
                    Color.black.opacity(0.42)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

private struct AIscendLaunchMarkStage: View {
    let size: CGFloat
    let didAppear: Bool
    let glowPulse: Bool
    let orbitRotation: Double
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(glowPulse && !reduceMotion ? 0.34 : 0.20),
                            AIscendTheme.Colors.accentPrimary.opacity(0.10),
                            .clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: size * 0.72
                    )
                )
                .scaleEffect(glowPulse && !reduceMotion ? 1.08 : 0.98)

            Circle()
                .stroke(AIscendTheme.Colors.borderSubtle.opacity(0.58), lineWidth: AIscendTheme.Stroke.thin)
                .frame(width: size * 0.96, height: size * 0.96)

            AIscendLaunchOrbitRing(size: size, rotation: orbitRotation, reduceMotion: reduceMotion)

            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceGlass.opacity(0.96),
                            AIscendTheme.Colors.elevatedSurface.opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.55, height: size * 0.55)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.24),
                                    AIscendTheme.Colors.accentGlow.opacity(0.38),
                                    Color.white.opacity(0.07)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: AIscendTheme.Stroke.thin
                        )
                )
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(glowPulse && !reduceMotion ? 0.30 : 0.18), radius: size * 0.18, y: size * 0.07)

            AIscendBrandMark(size: size * 0.42, showsWordmark: false)
                .scaleEffect(glowPulse && !reduceMotion ? 1.02 : 0.98)

            AIscendLaunchGlassSweep(size: size, isActive: glowPulse, reduceMotion: reduceMotion)
        }
        .frame(width: size * 1.18, height: size * 1.18)
        .scaleEffect(didAppear ? 1 : 0.9)
        .opacity(didAppear ? 1 : 0)
    }
}

private struct AIscendLaunchOrbitRing: View {
    let size: CGFloat
    let rotation: Double
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0.05, to: 0.28)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentCyan.opacity(0.0),
                            AIscendTheme.Colors.accentCyan.opacity(0.88)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 2.25, lineCap: .round)
                )
                .rotationEffect(.degrees(reduceMotion ? 0 : rotation))

            Circle()
                .trim(from: 0.56, to: 0.76)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(0.0),
                            AIscendTheme.Colors.accentGlow.opacity(0.75)
                        ],
                        startPoint: .trailing,
                        endPoint: .leading
                    ),
                    style: StrokeStyle(lineWidth: 1.7, lineCap: .round)
                )
                .rotationEffect(.degrees(reduceMotion ? 0 : -rotation * 0.72))

            ForEach(0..<6, id: \.self) { index in
                Circle()
                    .fill(index.isMultiple(of: 2) ? AIscendTheme.Colors.accentCyan : AIscendTheme.Colors.accentGlow)
                    .frame(width: index.isMultiple(of: 3) ? 4.5 : 3.2, height: index.isMultiple(of: 3) ? 4.5 : 3.2)
                    .opacity(0.68)
                    .offset(y: -size * 0.51)
                    .rotationEffect(.degrees(Double(index) * 60 + (reduceMotion ? 0 : rotation * 0.32)))
            }
        }
        .frame(width: size, height: size)
    }
}

private struct AIscendLaunchGlassSweep: View {
    let size: CGFloat
    let isActive: Bool
    let reduceMotion: Bool

    var body: some View {
        LinearGradient(
            colors: [
                .clear,
                Color.white.opacity(0.24),
                .clear
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .frame(width: size * 0.70, height: size * 0.18)
        .rotationEffect(.degrees(-24))
        .offset(x: reduceMotion ? -size * 0.38 : (isActive ? size * 0.30 : -size * 0.42), y: -size * 0.10)
        .mask(
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .frame(width: size * 0.55, height: size * 0.55)
        )
        .opacity(reduceMotion ? 0.14 : 0.66)
    }
}

private struct AIscendLaunchTitleBlock: View {
    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            Text("AIscend")
                .font(.system(size: 42, weight: .bold, design: .default))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            Text("Private analysis workspace")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
    }
}

private struct AIscendLaunchProgressStrip: View {
    let progress: CGFloat
    let shimmerOffset: CGFloat
    let activeStep: LaunchStatusStep
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            GeometryReader { proxy in
                let width = proxy.size.width

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.62))

                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentCyan.opacity(0.92),
                                    AIscendTheme.Colors.accentGlow,
                                    AIscendTheme.Colors.accentPrimary
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(16, width * progress))
                        .overlay(alignment: .leading) {
                            if !reduceMotion {
                                Rectangle()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                .clear,
                                                Color.white.opacity(0.48),
                                                .clear
                                            ],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: width * 0.30)
                                    .offset(x: width * shimmerOffset)
                                    .blendMode(.screen)
                            }
                        }
                        .clipShape(Capsule(style: .continuous))
                        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.28), radius: 14, y: 0)
                }
            }
            .frame(height: 5)

            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: activeStep.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 16)

                Text(activeStep.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)

                Spacer(minLength: 0)
            }
        }
    }
}

private struct AIscendLaunchStatusRail: View {
    let activeStep: LaunchStatusStep

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            ForEach(LaunchStatusStep.allCases) { step in
                AIscendLaunchStatusChip(
                    step: step,
                    isActive: activeStep == step,
                    isComplete: step.rawValue < activeStep.rawValue
                )
            }
        }
    }
}

private struct AIscendLaunchStatusChip: View {
    let step: LaunchStatusStep
    let isActive: Bool
    let isComplete: Bool

    private var accent: Color {
        isComplete ? AIscendTheme.Colors.success : (isActive ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            ZStack {
                Circle()
                    .fill(accent.opacity(isActive || isComplete ? 0.18 : 0.08))
                    .frame(width: 34, height: 34)

                Image(systemName: isComplete ? "checkmark" : step.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(accent)
            }

            Text(step.title)
                .aiscendTextStyle(.caption, color: isActive || isComplete ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(isActive ? 0.86 : 0.50))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(accent.opacity(isActive ? 0.28 : 0.10), lineWidth: AIscendTheme.Stroke.thin)
        )
    }
}

private struct AIscendLaunchFooter: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Circle()
                .fill(AIscendTheme.Colors.accentMint)
                .frame(width: 6, height: 6)
                .shadow(color: AIscendTheme.Colors.accentMint.opacity(0.42), radius: 8)

            Text("Encrypted local state")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.74)

            Spacer(minLength: AIscendTheme.Spacing.small)

            Text("Ready on device")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.70)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.64))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin)
        )
    }
}

#Preview("Launch Loading") {
    AIscendLaunchLoadingView()
        .preferredColorScheme(.dark)
}

#Preview("Launch Loading Compact") {
    AIscendLaunchLoadingView()
        .preferredColorScheme(.dark)
        .frame(width: 375, height: 620)
}
