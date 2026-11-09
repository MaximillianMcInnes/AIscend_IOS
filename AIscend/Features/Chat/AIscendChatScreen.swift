//
//  AIscendChatScreen.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI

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
    @State private var cendiEvent: CendiEvent?

    /// Raise this if your custom tab bar is taller.
    private let tabBarClearance: CGFloat = 86
    private let composerFadeHeight: CGFloat = 28

    /// While a reply types itself out the scroll follows every chunk; animating each of
    /// those stacked dozens of overlapping scroll animations.
    private var isRevealingReply: Bool {
        viewModel.isSending && !viewModel.isAwaitingReply
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(spacing: 0) {
                topBar

                if let errorMessage = viewModel.errorMessage {
                    errorBanner(message: errorMessage)
                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                        .padding(.bottom, AIscendTheme.Spacing.small)
                }

                messageScroller
            }

            if let transientNotice = viewModel.transientNotice {
                VStack {
                    AIscendChatTransientToast(text: transientNotice)
                        .padding(.top, 8)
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
        .onChange(of: viewModel.isAwaitingReply) { wasWaiting, isWaiting in
            // A reply landed: Cendi gives a little hop. Failures stay quiet.
            if wasWaiting, !isWaiting, viewModel.errorMessage == nil {
                cendiEvent = CendiEvent(.smallSuccess)
            }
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
                .padding(.top, AIscendTheme.Spacing.xSmall)
                .padding(.bottom, composerFocused ? AIscendTheme.Spacing.small : tabBarClearance + AIscendTheme.Spacing.small)
                .background(alignment: .top) {
                    // Solid backing down past the tab bar so messages don't show through;
                    // only the top edge fades.
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [AIscendTheme.Colors.appBackground.opacity(0), AIscendTheme.Colors.appBackground],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: composerFadeHeight)

                        AIscendTheme.Colors.appBackground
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

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            chromeButton(symbol: "sidebar.left") {
                dismissComposer()
                viewModel.presentHistory()
            }
            .accessibilityLabel("Chat history")

            HStack(spacing: 10) {
                CendiView(
                    mood: .happy,
                    size: 42,
                    state: viewModel.isAwaitingReply ? .thinking : .idle,
                    event: cendiEvent
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text("Cendi")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(statusLine)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(viewModel.isAwaitingReply ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.2), value: viewModel.isAwaitingReply)

            chromeButton(symbol: "square.and.pencil") {
                dismissComposer()
                Task {
                    await viewModel.requestNewConversation()
                }
            }
            .accessibilityLabel("New chat")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.xSmall)
        .padding(.bottom, AIscendTheme.Spacing.small)
    }

    private var statusLine: String {
        if viewModel.isAwaitingReply { return "Thinking…" }
        if viewModel.messages.isEmpty { return "Your glow-up buddy" }
        return viewModel.currentTitle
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
                            .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canSend)
                }
            }
            .padding(.leading, 38)
        }
        .scrollClipDisabled()
        .transition(.opacity)
    }

    private var messageScroller: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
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
                        AIscendChatEmptyState { prompt in
                            Task {
                                await viewModel.requestNewConversation()
                                viewModel.draft = prompt
                                await viewModel.sendCurrentDraft()
                            }
                        }
                    } else {
                        ForEach(viewModel.messages) { message in
                            AIscendChatMessageBubble(
                                message: message,
                                onCopy: viewModel.copiedAssistantMessage
                            )
                            .equatable()
                        }

                        if viewModel.isAwaitingReply {
                            AIscendChatSearchingIndicator(startedAt: viewModel.replyStartedAt ?? .now)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else if viewModel.messages.last?.sender == .bot, !viewModel.isSending {
                            followUpChips
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xSmall)
                .padding(.bottom, AIscendTheme.Spacing.large + composerFadeHeight)
            }
            .defaultScrollAnchor(viewModel.showEmptyState ? .top : .bottom)
            .scrollDismissesKeyboard(.interactively)
            .aiscendPausesAnimationsWhileScrolling()
            .onChange(of: viewModel.scrollTrigger) { _, _ in
                if isRevealingReply {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                } else {
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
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
        VStack(spacing: AIscendTheme.Spacing.medium) {
            CendiView(mood: .waiting, size: 96, isInteractive: false)
            Text("Sign in to chat with Cendi")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Your chats stay private to your account.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, AIscendTheme.Spacing.xxLarge)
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
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: "261820").opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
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
            .containerRelativeFrame(.vertical, alignment: .bottom) { height, _ in height * 0.84 }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.bottom, AIscendTheme.Spacing.small)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
