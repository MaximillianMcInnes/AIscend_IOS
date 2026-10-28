//
//  AIscendChatScreen.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

struct AIscendChatScreenContainer: View {
    let session: AuthSessionStore
    let onPremiumUpsell: () -> Void
    @Binding private var pendingDraft: String?
    @State private var viewModel: AIscendChatViewModel

    init(
        session: AuthSessionStore,
        pendingDraft: Binding<String?> = .constant(nil),
        onPremiumUpsell: @escaping () -> Void = {}
    ) {
        self.session = session
        self.onPremiumUpsell = onPremiumUpsell
        self._pendingDraft = pendingDraft
        _viewModel = State(initialValue: AIscendChatViewModel.shared(session: session))
    }

    var body: some View {
        AIscendChatScreen(
            viewModel: viewModel,
            onPremiumUpsell: onPremiumUpsell
        )
            .task(id: session.user?.id) {
                await viewModel.syncWithSession()
            }
            .task(id: pendingDraft) {
                consumePendingDraftIfNeeded()
            }
            .onAppear { viewModel.isScreenVisible = true }
            .onDisappear { viewModel.isScreenVisible = false }
            .aiscendReplayPrivate()
    }

    private func consumePendingDraftIfNeeded() {
        guard let pendingDraft else {
            return
        }

        let trimmedDraft = pendingDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDraft.isEmpty else {
            self.pendingDraft = nil
            return
        }

        viewModel.preparePrefilledDraft(trimmedDraft)
        self.pendingDraft = nil
    }
}

private struct AIscendChatScreen: View {
    @Bindable var viewModel: AIscendChatViewModel
    let onPremiumUpsell: () -> Void
    @FocusState private var composerFocused: Bool
    @StateObject private var paywallRouter = PaywallRouter.shared

    /// Raise this if your custom tab bar is taller.
    private let tabBarClearance: CGFloat = 86
    private let composerFadeHeight: CGFloat = 36

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                ambientDecor

                VStack(spacing: 0) {
                    topBar

                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(message: errorMessage)
                            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                            .padding(.top, AIscendTheme.Spacing.small)
                    }

                    messageScroller
                }

                if let transientNotice = viewModel.transientNotice {
                    VStack {
                        AIscendChatTransientToast(text: transientNotice)
                            .padding(.top, geometry.safeAreaInsets.top + 8)

                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
                }

                if viewModel.isHistoryPresented {
                    historyOverlay
                        .zIndex(4)
                }

                if viewModel.isBootstrapping {
                    AIscendChatBootOverlay()
                        .transition(.opacity)
                        .zIndex(5)
                }
            }
            .onChange(of: viewModel.isPremiumUpsellPresented) { _, isPresented in
                guard isPresented else {
                    return
                }

                viewModel.dismissPremiumUpsell()
                onPremiumUpsell()
            }
            .fullScreenCover(item: $paywallRouter.activePaywall) { route in
                PaywallView(presentation: route.presentation) {
                    paywallRouter.activePaywall = nil
                }
            }
            .sheet(isPresented: $viewModel.isAIDataConsentPresented) {
                AIscendChatDataConsentView(
                    onAllow: { Task { await viewModel.allowAIDataSharing() } },
                    onDecline: { viewModel.declineAIDataSharing() }
                )
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                composer
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.top, AIscendTheme.Spacing.small)
                    .padding(.bottom, composerFocused ? AIscendTheme.Spacing.small : tabBarClearance + AIscendTheme.Spacing.medium)
                    .background(alignment: .top) {
                        // Solid backing from just above the composer down past the tab bar, so
                        // messages don't show through around it; only the top edge fades.
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.appBackground.opacity(0),
                                    AIscendTheme.Colors.appBackground.opacity(0.94)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: composerFadeHeight)

                            AIscendTheme.Colors.appBackground.opacity(0.97)
                        }
                        .padding(.top, -composerFadeHeight)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                    }
                    .animation(.easeOut(duration: 0.22), value: composerFocused)
            }
            .onChange(of: viewModel.isHistoryPresented) { _, isPresented in
                if isPresented {
                    dismissComposer()
                }
            }
            .onChange(of: viewModel.composerFocusRequestToken) { _, _ in
                composerFocused = true
            }
        }
    }

    private var ambientDecor: some View {
        ZStack {
            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(0.16),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 320
            )
            .offset(x: 110, y: -120)

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentCyan.opacity(0.06),
                    .clear
                ],
                center: .topLeading,
                startRadius: 0,
                endRadius: 210
            )
            .offset(x: -120, y: -160)
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            chromeButton(symbol: "sidebar.left") {
                dismissComposer()
                viewModel.presentHistory()
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendCoachAvatar(size: 40, isThinking: viewModel.isAwaitingReply)

                VStack(alignment: .leading, spacing: 2) {
                    Text("AIscend Coach")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(viewModel.isAwaitingReply ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.success)
                            .frame(width: 6, height: 6)
                        Text(viewModel.isAwaitingReply ? "Searching the web…" : viewModel.currentTitle)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.2), value: viewModel.isAwaitingReply)

            chromeButton(symbol: "square.and.pencil", action: {
                dismissComposer()
                Task {
                    await viewModel.requestNewConversation()
                }
            })
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendChatPalette.chrome)
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                        .stroke(AIscendChatPalette.surfaceBorder, lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 12)
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.medium)
    }

    private static let followUps = [
        "Turn this into a daily plan",
        "Explain it simpler",
        "What should I do today?",
        "What products do I need?"
    ]

    private var followUpChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(Self.followUps, id: \.self) { prompt in
                    Button {
                        AIscendHaptics.selection()
                        viewModel.draft = prompt
                        Task { await viewModel.sendCurrentDraft() }
                    } label: {
                        Text(prompt)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)))
                            .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canSend)
                }
            }
            .padding(.leading, 38)
        }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var messageScroller: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if viewModel.showQuotaBanner {
                        AIscendChatQuotaBanner(
                            quota: viewModel.quota,
                            style: .prominent,
                            onUpgradeTap: viewModel.presentPremiumUpsell
                        )
                    }

                    if !viewModel.isAuthenticated {
                        authRequiredState
                    } else if viewModel.showEmptyState {
                        AIscendChatEmptyState(
                            onStart: {
                                Task {
                                    await viewModel.requestNewConversation()
                                    composerFocused = true
                                }
                            },
                            onPromptTap: { prompt in
                                Task {
                                    await viewModel.requestNewConversation()
                                    viewModel.draft = prompt
                                    composerFocused = true
                                    await viewModel.sendCurrentDraft()
                                }
                            }
                        )
                    } else {
                        ForEach(viewModel.messages) { message in
                            AIscendChatMessageBubble(
                                message: message,
                                onCopy: viewModel.copiedAssistantMessage
                            )
                        }

                        if viewModel.isAwaitingReply {
                            HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
                                AIscendCoachAvatar(size: 30, isThinking: true)
                                AIscendChatSearchingIndicator(startedAt: viewModel.replyStartedAt ?? .now)
                                Spacer(minLength: 0)
                            }
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else if viewModel.messages.last?.sender == .bot {
                            followUpChips
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Spacing.xLarge + composerFadeHeight)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture().onEnded {
                    dismissComposer()
                }
            )
            .onChange(of: viewModel.scrollTrigger) { _, _ in
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
        }
    }

    private var composer: some View {
        AIscendChatComposer(
            text: $viewModel.draft,
            isSending: viewModel.isSending,
            isDisabled: !viewModel.canSend,
            focusBinding: $composerFocused,
            onSend: {
                composerFocused = true
                Task {
                    await viewModel.sendCurrentDraft()
                }
            }
        )
    }

    private var authRequiredState: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendBadge(
                title: "Secure access",
                symbol: "lock.fill",
                style: .accent
            )

            AIscendSectionHeader(
                title: "Sign in to continue the conversation",
                subtitle: "AIscend keeps chat history private to the authenticated account, so the advisor screen stays locked until Firebase restores the session."
            )
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .aiscendChatGlassCard(cornerRadius: 30, glowOpacity: 0.08)
    }

    private func chromeButton(symbol: String, action: @escaping () -> Void) -> some View {
        AIscendTopBarButton(symbol: symbol, action: action)
    }

    private func dismissComposer() {
        composerFocused = false
        viewModel.clearError()
    }

    private func errorBanner(message: String) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.warning)

            Text(message)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)

            Spacer(minLength: 0)

            Button(action: viewModel.clearError) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: "261820").opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AIscendTheme.Colors.error.opacity(0.36), lineWidth: 1)
        )
    }

    private var historyOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.42)
                .ignoresSafeArea()
                .onTapGesture {
                    viewModel.dismissHistory()
                }

            AIscendChatHistoryPanel(
                sections: viewModel.groupedThreads,
                activeThreadID: viewModel.activeThreadID,
                quota: viewModel.quota,
                onNewChat: {
                    composerFocused = true
                    viewModel.startNewConversation()
                },
                onSelect: { thread in
                    composerFocused = false
                    viewModel.selectThread(thread)
                },
                onDismiss: viewModel.dismissHistory,
                onUpgradeTap: viewModel.presentPremiumUpsell
            )
            .frame(maxWidth: .infinity)
            .frame(maxHeight: UIScreen.main.bounds.height * 0.84)
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.bottom, AIscendTheme.Spacing.small)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
