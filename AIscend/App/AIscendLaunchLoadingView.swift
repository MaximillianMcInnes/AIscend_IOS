//
//  AIscendLaunchLoadingView.swift
//  AIscend
//
//  Created by Codex on 5/8/26.
//

import SwiftUI

struct InitialAppLoader: View {
    var onComplete: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hasStarted = false
    @State private var currentStepIndex = 0
    @State private var completedStepIDs: Set<InitialAppLoaderStep.ID> = []
    @State private var isFinishing = false
    @State private var loaderProgress: CGFloat = 0.08
    @State private var sweepOffset: CGFloat = -0.32
    @State private var markScale: CGFloat = 0.96
    @State private var didCallComplete = false

    private let steps = InitialAppLoaderStep.defaultSteps

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                InitialAppLoaderBackground()

                VStack(spacing: AIscendTheme.Spacing.large) {
                    Spacer(minLength: 0)

                    VStack(spacing: AIscendTheme.Spacing.large) {
                        logoMark
                        statusStack
                        progressTrack
                    }
                    .frame(width: min(max(proxy.size.width - AIscendTheme.Spacing.screenInset * 2, 260), 380))
                    .scaleEffect(isFinishing && !reduceMotion ? 0.985 : 1)
                    .opacity(isFinishing ? 0 : 1)
                    .offset(y: isFinishing && !reduceMotion ? -8 : 0)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .safeAreaPadding(.vertical, AIscendTheme.Spacing.large)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(activeStep.message)
        .task {
            await runSequence()
        }
    }

    private var activeStep: InitialAppLoaderStep {
        steps[min(currentStepIndex, steps.count - 1)]
    }

    private var logoMark: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow.opacity(0.22),
                                AIscendTheme.Colors.accentPrimary.opacity(0.10),
                                .clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 112
                        )
                    )
                    .frame(width: 168, height: 168)
                    .scaleEffect(hasStarted && !reduceMotion ? 1.04 : 0.96)
                    .opacity(hasStarted ? 1 : 0)

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.12),
                                AIscendTheme.Colors.surfaceGlass.opacity(0.82),
                                AIscendTheme.Colors.elevatedSurface.opacity(0.94)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 96, height: 96)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.24),
                                        AIscendTheme.Colors.accentGlow.opacity(0.34),
                                        Color.white.opacity(0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.18), radius: 26, y: 14)

                AIscendBrandMark(size: 70, showsWordmark: false)
            }
            .scaleEffect(markScale)
            .opacity(hasStarted ? 1 : 0)
            .offset(y: hasStarted ? 0 : 8)

            VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Aiscend")
                    .font(.system(size: 32, weight: .bold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("Your Personal aesthetician")
                    .font(.system(size: 13, weight: .semibold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .opacity(hasStarted ? 1 : 0)
            .offset(y: hasStarted ? 0 : 6)
        }
    }

    private var statusStack: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                ForEach(steps.indices, id: \.self) { index in
                    InitialAppLoaderStatusLine(
                        step: steps[index],
                        isActive: currentStepIndex == index,
                        isComplete: completedStepIDs.contains(steps[index].id)
                    )
                    .opacity(currentStepIndex == index ? 1 : 0)
                    .scaleEffect(currentStepIndex == index && !reduceMotion ? 1 : 0.985)
                    .offset(y: currentStepIndex == index || reduceMotion ? 0 : 8)
                }
            }
            .frame(height: 28)

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(steps) { step in
                    Circle()
                        .fill(completedStepIDs.contains(step.id) ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted.opacity(0.34))
                        .frame(width: 5, height: 5)
                        .scaleEffect(activeStep.id == step.id && !reduceMotion ? 1.2 : 1)
                        .animation(.easeOut(duration: 0.22), value: completedStepIDs)
                }
            }
            .opacity(0.82)
        }
    }

    private var progressTrack: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.09))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentCyan.opacity(0.88),
                                AIscendTheme.Colors.accentGlow,
                                Color.white.opacity(0.92)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(18, width * loaderProgress))
                    .overlay(alignment: .leading) {
                        if !reduceMotion {
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            .clear,
                                            Color.white.opacity(0.42),
                                            .clear
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: width * 0.28)
                                .offset(x: width * sweepOffset)
                                .blendMode(.screen)
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.20), radius: 12)
            }
        }
        .frame(height: 4)
        .opacity(hasStarted ? 1 : 0)
        .offset(y: hasStarted ? 0 : 6)
    }

    @MainActor
    private func runSequence() async {
        guard !didCallComplete else {
            return
        }

        if reduceMotion {
            hasStarted = true
            markScale = 1
            currentStepIndex = steps.count - 1
            completedStepIDs = Set(steps.map(\.id))
            loaderProgress = 1
            try? await Task.sleep(nanoseconds: 220_000_000)
            completeOnce()
            return
        }

        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            hasStarted = true
            markScale = 1
        }

        withAnimation(.linear(duration: 0.72).repeatForever(autoreverses: false)) {
            sweepOffset = 1.08
        }

        for index in steps.indices {
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.16)) {
                currentStepIndex = index
                loaderProgress = CGFloat(index) / CGFloat(max(steps.count, 1)) + 0.16
            }

            try? await Task.sleep(nanoseconds: steps[index].displayNanoseconds)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.20, dampingFraction: 0.80)) {
                completedStepIDs.insert(steps[index].id)
                loaderProgress = CGFloat(index + 1) / CGFloat(max(steps.count, 1))
                markScale = 1.018
            }

            try? await Task.sleep(nanoseconds: 80_000_000)

            withAnimation(.easeOut(duration: 0.14)) {
                markScale = 1
            }
        }

        try? await Task.sleep(nanoseconds: 80_000_000)
        withAnimation(.easeInOut(duration: 0.22)) {
            isFinishing = true
        }

        try? await Task.sleep(nanoseconds: 160_000_000)
        completeOnce()
    }

    @MainActor
    private func completeOnce() {
        guard !didCallComplete else {
            return
        }

        didCallComplete = true
        onComplete()
    }
}

struct AIscendLaunchLoadingView: View {
    var onComplete: () -> Void = {}

    var body: some View {
        InitialAppLoader(onComplete: onComplete)
    }
}

private struct InitialAppLoaderStep: Identifiable, Hashable {
    let id: String
    let message: String
    let displayNanoseconds: UInt64

    static let defaultSteps: [InitialAppLoaderStep] = [
        InitialAppLoaderStep(
            id: "routine",
            message: "Fetching your routine",
            displayNanoseconds: 220_000_000
        ),
        InitialAppLoaderStep(
            id: "insights",
            message: "Searching your new data and insights",
            displayNanoseconds: 260_000_000
        ),
        InitialAppLoaderStep(
            id: "dashboard",
            message: "Preparing your dashboard",
            displayNanoseconds: 200_000_000
        )
    ]
}

private struct InitialAppLoaderStatusLine: View {
    let step: InitialAppLoaderStep
    let isActive: Bool
    let isComplete: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Text(step.message)
                .aiscendTextStyle(.secondaryBody, color: isActive ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            ZStack {
                Circle()
                    .fill(isComplete ? AIscendTheme.Colors.success.opacity(0.16) : Color.white.opacity(0.08))
                    .frame(width: 18, height: 18)

                Image(systemName: isComplete ? "checkmark" : "ellipsis")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
            }
            .opacity(isActive || isComplete ? 1 : 0)
            .scaleEffect(isComplete ? 1 : 0.94)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct InitialAppLoaderBackground: View {
    var body: some View {
        ZStack {
            AIscendBackdrop()

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(0.12),
                    AIscendTheme.Colors.accentPrimary.opacity(0.08),
                    .clear
                ],
                center: .center,
                startRadius: 0,
                endRadius: 340
            )

            LinearGradient(
                colors: [
                    Color.black.opacity(0.12),
                    .clear,
                    Color.black.opacity(0.30)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

#Preview("Initial App Loader") {
    InitialAppLoader()
        .preferredColorScheme(.dark)
}

#Preview("Initial App Loader Compact") {
    InitialAppLoader()
        .preferredColorScheme(.dark)
        .frame(width: 375, height: 620)
}
