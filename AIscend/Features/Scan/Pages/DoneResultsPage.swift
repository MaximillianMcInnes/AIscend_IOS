//
//  DoneResultsPage.swift
//  AIscend
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct DoneResultsPage: View {
    let pageIndex: Int
    let totalPages: Int
    let title: String
    let subtitle: String
    let isPremium: Bool
    let cards: [ResultsCompletionCardModel]
    let primaryTitle: String
    let allowsPostResultActions: Bool
    let onPrimary: () -> Void
    let onOpenResults: () -> Void
    let onOpenChat: () -> Void
    let onOpenCheckIn: () -> Void
    let onOpenStreakHub: () -> Void
    let streakDays: Int
    let checkedInToday: Bool
    let badgeCount: Int
    let onShare: () -> Void
    let onReturnHome: () -> Void
    let showsBackToOverviewAction: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var completionStepIndex = 0

    private var slides: [ScanCompletionSlide] {
        [
            ScanCompletionSlide(
                id: "saved",
                symbol: "checkmark.circle.fill",
                title: "Scan complete.",
                body: "Your results are saved securely to your account.",
                hint: "Tap below to continue.",
                primaryLabel: "Continue"
            ),
            ScanCompletionSlide(
                id: "anytime",
                symbol: "chart.bar.xaxis",
                title: isPremium ? "Your results are always here." : "Your preview is always here.",
                body: isPremium
                    ? "You can come back and view your breakdown whenever you want."
                    : "You can revisit the overall score, harmony read, and descriptive eye-area preview.",
                hint: "Tap below to continue.",
                primaryLabel: "Next",
                secondary: isPremium && showsBackToOverviewAction ? ScanCompletionSecondaryAction(
                    label: "Open results",
                    symbol: "chart.bar.xaxis",
                    action: onOpenResults
                ) : nil
            ),
            ScanCompletionSlide(
                id: "chat",
                symbol: "message.fill",
                title: isPremium ? "Ask the AI about any feature." : "Ask the AI about your preview.",
                body: isPremium
                    ? "Get personalised explanations and advice based on your scan."
                    : "Premium unlocks scan-wide AI insights, recommendations, and deeper feature explanations.",
                hint: "Tap below to continue.",
                primaryLabel: "Next",
                secondary: isPremium ? ScanCompletionSecondaryAction(
                    label: "Open chatbot",
                    symbol: "message.fill",
                    action: onOpenChat
                ) : nil
            ),
            ScanCompletionSlide(
                id: "glowup",
                symbol: "sparkles",
                title: isPremium ? "Let's go to your Glow-Up plan." : "Unlock Your Full Facial Analysis",
                body: isPremium
                    ? "Your routine and next steps are ready."
                    : "Access advanced AI-powered breakdowns, facial presentation metrics, and personalised improvement insights.",
                hint: "You can revisit results anytime.",
                primaryLabel: isPremium ? "Go to Glow-Up" : "Unlock with Premium"
            )
        ]
    }

    private var slide: ScanCompletionSlide {
        slides[min(max(completionStepIndex, 0), max(slides.count - 1, 0))]
    }

    private var isLastSlide: Bool {
        completionStepIndex == slides.count - 1
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Spacer(minLength: geometry.safeAreaInsets.top + AIscendTheme.Spacing.large)

                slideContent
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity)

                Spacer(minLength: AIscendTheme.Spacing.large)

                bottomActions
                    .padding(.bottom, geometry.safeAreaInsets.bottom + AIscendTheme.Spacing.medium)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            notify(.success)
        }
        .onChange(of: completionStepIndex) { _, _ in
            if isLastSlide {
                notify(.success)
            } else {
                impact(style: .light)
            }
        }
    }

    private var slideContent: some View {
        VStack(spacing: 0) {
            ZStack {
                RadialGradient(
                    colors: [
                        AIscendTheme.Colors.accentPrimary.opacity(0.18),
                        Color(hex: "E858FF").opacity(0.07),
                        .clear
                    ],
                    center: .center,
                    startRadius: 12,
                    endRadius: 142
                )
                .frame(width: 284, height: 284)
                .accessibilityHidden(true)

                VStack(spacing: AIscendTheme.Spacing.medium) {
                    if slide.id == "saved" {
                        ResultsSuccessMark()
                            .padding(.bottom, AIscendTheme.Spacing.small)
                    } else {
                        Image(systemName: slide.symbol)
                            .font(.system(size: 46, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .padding(.bottom, AIscendTheme.Spacing.small)
                    }

                    Text(slide.title)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(slide.body)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 320)

                    if let hint = slide.hint {
                        Text(hint)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted.opacity(0.84))
                            .padding(.top, 2)
                    }

                    DoneResultsProgressStrip(
                        total: slides.count,
                        currentIndex: completionStepIndex
                    )
                    .padding(.top, AIscendTheme.Spacing.small)

                    if let secondary = slide.secondary, allowsPostResultActions {
                        Button {
                            impact(style: .soft)
                            secondary.action()
                        } label: {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: secondary.symbol)
                                    .font(.system(size: 14, weight: .semibold))

                                Text(secondary.label)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            }
                            .padding(.horizontal, AIscendTheme.Spacing.medium)
                            .padding(.vertical, 10)
                            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.055)))
                            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, AIscendTheme.Spacing.small)
                    }

                    if isLastSlide && !isPremium {
                        PremiumGateView(
                            onUnlock: onPrimary,
                            onStartTrial: onPrimary
                        )
                        .padding(.top, AIscendTheme.Spacing.medium)
                    }
                }
                .id(slide.id)
                .transition(
                    reduceMotion || voiceOverEnabled
                    ? .opacity
                    : .asymmetric(
                        insertion: .modifier(
                            active: CompletionSlideTransitionModifier(offset: 14, opacity: 0),
                            identity: CompletionSlideTransitionModifier(offset: 0, opacity: 1)
                        ),
                        removal: .modifier(
                            active: CompletionSlideTransitionModifier(offset: -10, opacity: 0),
                            identity: CompletionSlideTransitionModifier(offset: 0, opacity: 1)
                        )
                    )
                )
            }
        }
    }

    private var bottomActions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: handlePrimary) {
                AIscendButtonLabel(
                    title: slide.primaryLabel,
                    trailingSymbol: isLastSlide && !isPremium ? "lock.fill" : "arrow.right"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .resultsCardEntrance(index: 0, verticalOffset: 8)

            if isLastSlide {
                if allowsPostResultActions {
                    Button {
                        impact(style: .soft)
                        onShare()
                    } label: {
                        AIscendButtonLabel(title: "Share result card", leadingSymbol: "square.and.arrow.up")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .resultsCardEntrance(index: 1, verticalOffset: 8)
                }

                Button(action: onReturnHome) {
                    AIscendButtonLabel(title: isPremium ? "Back to Dashboard" : "Maybe Later", leadingSymbol: "xmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
                .resultsCardEntrance(index: 2, verticalOffset: 8)
            }
        }
    }

    private func handlePrimary() {
        impact(style: isLastSlide ? .medium : .soft)

        guard allowsPostResultActions else {
            onReturnHome()
            return
        }

        guard !isLastSlide else {
            onPrimary()
            return
        }

        setCompletionStep(completionStepIndex + 1)
    }

    private func setCompletionStep(_ index: Int) {
        let nextIndex = min(max(index, 0), slides.count - 1)
        guard nextIndex != completionStepIndex else {
            return
        }

        if reduceMotion || voiceOverEnabled {
            completionStepIndex = nextIndex
        } else {
            withAnimation(ResultsMotion.standardSpring) {
                completionStepIndex = nextIndex
            }
        }
    }

    private func impact(style: UIImpactFeedbackGenerator.FeedbackStyle) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: style).impactOccurred()
        #endif
    }

    private func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(type)
        #endif
    }
}

private struct ScanCompletionSlide: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let body: String
    let hint: String?
    let primaryLabel: String
    var secondary: ScanCompletionSecondaryAction?
}

private struct ScanCompletionSecondaryAction {
    let label: String
    let symbol: String
    let action: () -> Void
}

private struct DoneResultsProgressStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let total: Int
    let currentIndex: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index <= currentIndex ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.14))
                    .frame(width: index == currentIndex ? 22 : 7, height: 7)
                    .shadow(
                        color: index == currentIndex ? AIscendTheme.Colors.accentGlow.opacity(0.35) : .clear,
                        radius: 8,
                        x: 0,
                        y: 0
                    )
            }
        }
        .animation(
            ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion),
            value: currentIndex
        )
        .accessibilityLabel("Completion step \(currentIndex + 1) of \(max(total, 1))")
    }
}

private struct CompletionSlideTransitionModifier: ViewModifier {
    let offset: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .opacity(opacity)
    }
}

private struct ResultsSuccessMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0.001)
                .stroke(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentGlow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            ResultsCheckmarkShape()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0.001)
                .stroke(
                    AIscendTheme.Colors.accentGlow,
                    style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                )
                .padding(19)

            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(index == 1 ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentCyan)
                    .frame(width: 5, height: 5)
                    .offset(y: -49)
                    .rotationEffect(.degrees(Double(index) * 120 + 18))
                    .scaleEffect(drawn || reduceMotion ? 1 : 0.2)
                    .opacity(drawn || reduceMotion ? 0.78 : 0)
            }
        }
        .frame(width: 94, height: 94)
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.22), radius: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scan completed successfully")
        .onAppear {
            guard !drawn else { return }
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
                drawn = true
            }
        }
    }
}

private struct ResultsCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.maxY - rect.height * 0.18))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY + rect.height * 0.16))
        }
    }
}
