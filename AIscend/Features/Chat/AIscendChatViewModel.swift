//
//  AIscendChatViewModel.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications

struct AIscendChatReplyPresentation {
    enum Phase { case preparing, pending, received, revealing, completed, failed }

    let id: String
    let threadID: String?
    private(set) var phase: Phase = .preparing

    @discardableResult
    mutating func move(from expected: Phase, to next: Phase, id: String) -> Bool {
        guard self.id == id, phase == expected else { return false }
        phase = next
        return true
    }

    func activity(viewedThreadID: String?, isVisible: Bool) -> CendiActivity {
        guard isVisible, let threadID, threadID == viewedThreadID else { return .idle }
        switch phase {
        case .preparing, .received: return .idle
        case .pending: return .processing
        case .revealing: return .speaking
        case .completed: return .completion
        case .failed: return .failure
        }
    }
}

@MainActor
@Observable
final class AIscendChatViewModel {
    var draft: String = ""
    var messages: [AIscendChatMessage] = []
    var threads: [AIscendChatThread] = []
    var quota: AIscendChatQuota = .unknown
    var isBootstrapping: Bool = false
    var isSending: Bool = false
    /// Client-observable stages of each reply this session, keyed by the reply's message ID.
    var replySteps: [String: [AIscendChatStep]] = [:]
    private var replyPresentation: AIscendChatReplyPresentation?
    @ObservationIgnored private var fullRevealMessage: AIscendChatMessage?
    /// Hidden surfaces finish displaying the full text without continuing the animation.
    var isScreenVisible: Bool = false {
        didSet { if !isScreenVisible { stopReplyReveal() } }
    }
    var isHistoryPresented: Bool = false {
        didSet { if isHistoryPresented { stopReplyReveal() } }
    }
    var isPremiumUpsellPresented: Bool = false
    /// Shown before the first message is sent; nothing is sent until the user allows it.
    var isAIDataConsentPresented: Bool = false
    var errorMessage: String?
    var transientNotice: String?
    var scrollTrigger: Int = 0
    var composerFocusRequestToken: Int = 0

    private(set) var isDraftConversation: Bool = true
    private(set) var activeThreadID: String?
    private(set) var activeTitle: String = AIscendChatTitleBuilder.untitledFallback
    private(set) var currentCreatedAt: Date?

    let configuration: AIscendChatConfiguration
    let filters: AIscendChatFilters?

    @ObservationIgnored private let session: AuthSessionStore
    @ObservationIgnored private let repository: AIscendChatRepositoryProtocol
    @ObservationIgnored private let service: AIscendChatServiceProtocol
    @ObservationIgnored private let premiumAccessManager: PremiumAccessManager
    @ObservationIgnored private var loadedIdentityKey: String?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private let localStore: AIscendChatLocalStore
    /// Document ID reserved for a new conversation before its first save.
    private var draftThreadID: String?
    @ObservationIgnored private var replyBackgroundTask: UIBackgroundTaskIdentifier = .invalid

    private static var sharedInstance: AIscendChatViewModel?

    /// One chat for the whole app, so switching tabs mid-reply keeps the request, the
    /// pending state and the answer instead of starting a fresh screen.
    static func shared(session: AuthSessionStore) -> AIscendChatViewModel {
        if let sharedInstance { return sharedInstance }
        #if DEBUG
        // Lets the simulator show a full exchange without a real Firebase sign-in.
        let model = ProcessInfo.processInfo.arguments.contains("--uitest-chat-stub")
            ? AIscendChatViewModel(session: session, service: AIscendChatStubService())
            : AIscendChatViewModel(session: session)
        #else
        let model = AIscendChatViewModel(session: session)
        #endif
        sharedInstance = model
        return model
    }

    init(
        session: AuthSessionStore,
        repository: AIscendChatRepositoryProtocol = AIscendChatRepository(),
        service: AIscendChatServiceProtocol = AIscendChatService(),
        configuration: AIscendChatConfiguration = .live,
        filters: AIscendChatFilters? = nil,
        premiumAccessManager: PremiumAccessManager? = nil,
        localStore: AIscendChatLocalStore = .shared
    ) {
        self.session = session
        self.localStore = localStore
        self.repository = repository
        self.service = service
        self.configuration = configuration
        self.filters = filters
        self.premiumAccessManager = premiumAccessManager ?? PremiumAccessManager.shared
    }

    var currentTitle: String {
        if !isAuthenticated && messages.isEmpty && activeThreadID == nil {
            return "Cendi"
        }

        return activeTitle
    }

    var currentSubtitle: String {
        if quota.isPremium {
            return "Premium session"
        }

        if quota.isExhausted {
            return "Monthly access paused"
        }

        if let remainingChats = quota.remainingChats {
            return "\(remainingChats) chats remaining"
        }

        return "Secure advisor workspace"
    }

    var groupedThreads: [AIscendChatHistorySection] {
        AIscendChatGrouping.sections(from: threads)
    }

    var isAuthenticated: Bool {
        session.phase == .signedIn && chatIdentity != nil
    }

    var isAwaitingVisibleReply: Bool {
        replyPresentation?.phase == .pending && viewingThread(replyPresentation?.threadID)
    }

    var pendingReplyID: String? {
        replyPresentation?.phase == .pending ? replyPresentation?.id : nil
    }

    var cendiActivity: CendiActivity {
        replyPresentation?.activity(
            viewedThreadID: activeThreadID ?? draftThreadID,
            isVisible: isScreenVisible && !isHistoryPresented
        ) ?? .idle
    }

    func stopReplyReveal() {
        finishReplyReveal(completed: false)
    }

    var showQuotaBanner: Bool {
        quota.shouldShowUpsell
    }

    var workspaceState: AIscendChatWorkspaceState {
        AIscendChatWorkspaceState.resolve(
            isAuthenticated: isAuthenticated,
            isBootstrapping: isBootstrapping,
            threads: threads,
            messages: messages,
            prefersFreshConversation: prefersFreshConversation
        )
    }

    var canSend: Bool {
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return isAuthenticated && !trimmedDraft.isEmpty && !isSending
    }

    var shouldBlockNewConversation: Bool {
        quota.isExhausted && activeThreadID == nil && messages.isEmpty
    }

    var showEmptyState: Bool {
        workspaceState == .empty || workspaceState == .draft
    }

    var premiumURL: URL? {
        configuration.premiumURL
    }

    func syncWithSession(force: Bool = false) async {
        let identityKey = session.user?.id ?? "signed-out"

        guard isAuthenticated else {
            loadedIdentityKey = identityKey
            threads = []
            messages = []
            quota = .unknown
            activeThreadID = nil
            isDraftConversation = true
            activeTitle = AIscendChatTitleBuilder.untitledFallback
            currentCreatedAt = nil
            isBootstrapping = false
            replyPresentation = nil
            fullRevealMessage = nil
            isSending = false
            endReplyBackgroundTask()
            return
        }

        guard force || loadedIdentityKey != identityKey else {
            return
        }

        if let loadedIdentityKey, loadedIdentityKey != identityKey {
            stopReplyReveal()
            replyPresentation = nil
            isSending = false
            endReplyBackgroundTask()
        }
        loadedIdentityKey = identityKey
        await loadWorkspace()
    }

    func loadWorkspace() async {
        guard let chatIdentity else {
            errorMessage = AIscendChatError.missingEmail.localizedDescription
            return
        }

        // Show the on-device copy straight away; Firestore refines it below.
        if threads.isEmpty, let userID {
            let cached = await localStore.threads(for: userID).map(\.thread)
            if !cached.isEmpty, threads.isEmpty {
                threads = cached.sorted { $0.updatedAt > $1.updatedAt }
                restoreActiveConversation(from: threads)
            }
        }

        let shouldShowLoadingState = messages.isEmpty && threads.isEmpty && !prefersFreshConversation
        if shouldShowLoadingState {
            isBootstrapping = true
        }
        errorMessage = nil

        do {
            async let loadedThreads = repository.loadThreads(for: chatIdentity.email, userID: chatIdentity.userID)
            async let repositoryQuota = repository.loadQuota(for: chatIdentity.email, userID: chatIdentity.userID)
            async let authQuota = service.loadAuthQuotaSnapshot()

            let remoteThreads = try await loadedThreads
            let mergedQuota = mergeQuota(repository: await repositoryQuota, auth: await authQuota)

            var pending: [AIscendChatThread] = []
            if let userID {
                let merged = await localStore.merge(remote: remoteThreads, for: userID)
                threads = merged.threads
                pending = merged.pending
            } else {
                threads = remoteThreads
            }
            quota = mergedQuota
            if !isSending {
                restoreActiveConversation(from: threads)
            }
            retrySync(pending)
        } catch {
            // Offline with a local copy is fine; only surface the error when there's nothing to show.
            if threads.isEmpty {
                errorMessage = userFacingMessage(for: error)
            }
        }

        isBootstrapping = false
    }

    func startNewConversation() {
        stopReplyReveal()
        isDraftConversation = true
        activeThreadID = nil
        draftThreadID = nil
        activeTitle = AIscendChatTitleBuilder.untitledFallback
        currentCreatedAt = nil
        messages = []
        errorMessage = nil
        isHistoryPresented = false
        scrollTrigger += 1
    }

    func requestNewConversation() async {
        guard await ensureCanCreateNewChat() else {
            return
        }

        startNewConversation()
    }

    func preparePrefilledDraft(_ prompt: String) {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else {
            return
        }

        startNewConversation()
        draft = trimmedPrompt
        composerFocusRequestToken += 1
    }

    func presentHistory() {
        isHistoryPresented = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    func dismissHistory() {
        isHistoryPresented = false
    }

    func selectThread(_ thread: AIscendChatThread) {
        isDraftConversation = false
        activate(thread)
        isHistoryPresented = false
    }

    func allowAIDataSharing() async {
        AIscendChatDataConsentStore.recordConsent()
        isAIDataConsentPresented = false
        await sendCurrentDraft()
    }

    func declineAIDataSharing() {
        isAIDataConsentPresented = false
        errorMessage = "AI Coach needs your permission to send your messages. Nothing was sent."
    }

    func sendCurrentDraft() async {
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedDraft.isEmpty, !isSending else {
            return
        }

        guard AIscendChatDataConsentStore.hasValidConsent else {
            isAIDataConsentPresented = true
            return
        }

        guard let chatIdentity else {
            errorMessage = AIscendChatError.missingEmail.localizedDescription
            return
        }

        let isCreatingNewThread = activeThreadID == nil && messages.isEmpty
        let canCreateNewThread = isCreatingNewThread ? await ensureCanCreateNewChat() : true
        guard !isSending, isAuthenticated, self.chatIdentity == chatIdentity else { return }

        if !canCreateNewThread {
            errorMessage = AIscendChatError.quotaExhausted.localizedDescription
            RetentionAnalyticsManager.shared.recordPremiumActionAttempted()
            PaywallRouter.shared.present(placement: .aiCoachLimit)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }

        draft = ""
        errorMessage = nil
        isSending = true
        let assistantID = UUID().uuidString

        // Keep the request alive for a while if the user leaves the app mid-reply.
        beginReplyBackgroundTask()
        let backgroundTask = replyBackgroundTask
        defer {
            if replyBackgroundTask == backgroundTask { endReplyBackgroundTask() }
        }

        if currentCreatedAt == nil {
            currentCreatedAt = .now
        }

        if activeThreadID == nil, draftThreadID == nil {
            draftThreadID = AIscendChatThreadID.make()
        }
        let threadID = activeThreadID ?? draftThreadID
        replyPresentation = AIscendChatReplyPresentation(id: assistantID, threadID: threadID)

        let userMessage = AIscendChatMessage.user(trimmedDraft)
        isDraftConversation = false
        messages.append(userMessage)

        if activeThreadID == nil && messages.filter({ $0.sender == .user }).count == 1 {
            activeTitle = AIscendChatTitleBuilder.title(from: trimmedDraft)
        }

        scrollTrigger += 1

        // Save the question straight away so it's in history even if the app is closed.
        let pendingSnapshot = AIscendChatThread(
            id: threadID,
            email: chatIdentity.requestEmail,
            title: activeTitle,
            messages: messages,
            updatedAt: .now,
            createdAt: currentCreatedAt ?? .now,
            sources: []
        )
        let previousLocalThread = threads.first { $0.id == threadID }
        await localStore.upsert(pendingSnapshot, needsSync: true, for: chatIdentity.userID)
        guard isCurrentReply(assistantID, for: chatIdentity) else { return }
        upsert(pendingSnapshot)

        do {
            let pendingStep = AIscendChatStep(kind: .search, detail: "Waiting for a reply to your question.")
            guard replyPresentation?.move(from: .preparing, to: .pending, id: assistantID) == true else { return }
            replySteps[assistantID] = [pendingStep]
            try Task.checkCancellation()
            let result = try await sendWithRetry(
                message: trimmedDraft,
                identity: chatIdentity
            )
            try Task.checkCancellation()
            let answer = AIscendChatAnswerCleaner.clean(result.answer)
            guard !answer.isEmpty else { throw AIscendChatError.invalidResponse }
            guard isCurrentReply(assistantID, for: chatIdentity),
                  replyPresentation?.move(from: .pending, to: .received, id: assistantID) == true else { return }
            AnalyticsManager.log(.aiCoachMessageSent, parameters: [
                "conversation_state": isCreatingNewThread ? "new" : "existing"
            ])

            finishStep(.search, of: assistantID)

            let assistantMessage = AIscendChatMessage(
                id: assistantID,
                sender: .bot,
                text: answer,
                sources: []
            )

            // Save the finished exchange before the typing animation, from a snapshot, so
            // leaving the tab or switching threads mid-reveal can't lose or mix it up.
            let snapshot = AIscendChatThread(
                id: threadID,
                email: chatIdentity.requestEmail,
                title: pendingSnapshot.title,
                messages: pendingSnapshot.messages + [assistantMessage],
                updatedAt: .now,
                createdAt: pendingSnapshot.createdAt,
                sources: []
            )
            await localStore.upsert(snapshot, needsSync: true, for: chatIdentity.userID)
            guard isCurrentReply(assistantID, for: chatIdentity) else { return }
            upsert(snapshot)
            let remoteSave = Task { [repository] in
                try await repository.save(thread: snapshot, userID: chatIdentity.userID)
            }

            // Only animate into the screen if it still shows this conversation.
            if viewingThread(threadID) {
                let shouldReveal = canAnimateReply && Self.revealLines(of: answer).filter {
                    !$0.trimmingCharacters(in: .whitespaces).isEmpty
                }.count > 1
                messages.append(
                    AIscendChatMessage(
                        id: assistantID,
                        sender: .bot,
                        text: shouldReveal ? "" : answer,
                        sources: []
                    )
                )
                if activeThreadID == nil {
                    activeThreadID = threadID
                    draftThreadID = nil
                }
                scrollTrigger += 1

                if shouldReveal {
                    replySteps[assistantID]?.append(
                        AIscendChatStep(kind: .write, detail: "Showing the received answer in sections.")
                    )
                    await revealAssistantMessage(assistantMessage)
                } else if isScreenVisible && !isHistoryPresented && UIApplication.shared.applicationState == .active {
                    replyPresentation?.move(from: .received, to: .completed, id: assistantID)
                }
            }
            guard isCurrentReply(assistantID, for: chatIdentity) else { return }
            notifyReplyIfAway(answer: answer, title: snapshot.displayTitle)

            do {
                let savedThread = try await remoteSave.value
                await localStore.upsert(savedThread, needsSync: false, for: chatIdentity.userID)
                guard isCurrentReply(assistantID, for: chatIdentity) else { return }
                upsert(savedThread)
                if viewingThread(savedThread.id) {
                    activeThreadID = savedThread.id
                    activeTitle = savedThread.displayTitle
                }
            } catch {
                guard isCurrentReply(assistantID, for: chatIdentity) else { return }
                showTransientNotice("Saved on this device · will sync")
            }

            await refreshQuota(for: chatIdentity)
            let referralViewModel = ReferralViewModel()
            await referralViewModel.activateAfterFirstChatIfNeeded()

            if isCurrentReply(assistantID, for: chatIdentity) { isSending = false }
        } catch {
            let cancelled = Task.isCancelled || error is CancellationError
            guard isCurrentReply(assistantID, for: chatIdentity),
                  replyPresentation?.move(from: .pending, to: cancelled ? .received : .failed, id: assistantID) == true else { return }
            replySteps[assistantID] = nil
            // Undo the early save of the unanswered question.
            if let previousLocalThread {
                upsert(previousLocalThread)
            } else {
                threads.removeAll { $0.id == threadID }
            }
            if let previousLocalThread {
                await localStore.restore(previousLocalThread, for: chatIdentity.userID)
            } else if let threadID {
                await localStore.remove(threadID: threadID, for: chatIdentity.userID)
            }
            guard isCurrentReply(assistantID, for: chatIdentity) else { return }
            // Nothing was answered: take the question back off screen and put it in the
            // composer, so one tap resends it instead of it being lost.
            if viewingThread(threadID) {
                messages.removeAll { $0.id == userMessage.id }
                if messages.isEmpty {
                    activeTitle = AIscendChatTitleBuilder.untitledFallback
                    isDraftConversation = true
                }
                if draft.isEmpty { draft = trimmedDraft }
                if !cancelled { errorMessage = userFacingMessage(for: error) }
            }
            isSending = false
        }
    }

    func copiedAssistantMessage() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        showTransientNotice("Copied")
    }

    func clearError() {
        errorMessage = nil
        if replyPresentation?.phase == .failed { replyPresentation = nil }
    }

    func presentPremiumUpsell() {
        RetentionAnalyticsManager.shared.recordPremiumActionAttempted()
        PaywallRouter.shared.present(placement: .aiCoachLimit)
    }

    func dismissPremiumUpsell() {
        isPremiumUpsellPresented = false
    }

}

private extension AIscendChatViewModel {
    var prefersFreshConversation: Bool {
        isDraftConversation && activeThreadID == nil && messages.isEmpty
    }

    var chatIdentity: AIscendChatIdentity? {
        AIscendChatIdentity(userID: userID, email: userEmail)
    }

    var userID: String? {
        let trimmed = session.user?.id.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    var userEmail: String? {
        let trimmed = session.user?.email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed.lowercased()
    }

    func restoreActiveConversation(from threads: [AIscendChatThread]) {
        if let activeThreadID,
           let activeThread = threads.first(where: { $0.id == activeThreadID })
        {
            if activeThread.hasRenderableMessages || !threads.contains(where: \.hasRenderableMessages) {
                activate(activeThread, closeHistory: false)
                return
            }
        }

        if prefersFreshConversation {
            activeThreadID = nil
            activeTitle = AIscendChatTitleBuilder.untitledFallback
            currentCreatedAt = nil
            return
        }

        if let latestRenderableThread = threads.first(where: \.hasRenderableMessages) {
            activate(latestRenderableThread, closeHistory: false)
            return
        }

        if let activeThreadID,
           let activeThread = threads.first(where: { $0.id == activeThreadID })
        {
            activate(activeThread, closeHistory: false)
            return
        }

        if messages.isEmpty, let latestThread = threads.first {
            activate(latestThread, closeHistory: false)
            return
        }

        if messages.isEmpty {
            activeThreadID = nil
            activeTitle = AIscendChatTitleBuilder.untitledFallback
            currentCreatedAt = nil
        }
    }

    /// True while the screen still shows the conversation with this ID (or the new one
    /// that is about to get it).
    func viewingThread(_ id: String?) -> Bool {
        guard let id else { return false }
        return activeThreadID == id || (activeThreadID == nil && draftThreadID == id)
    }

    func isCurrentReply(_ id: String, for identity: AIscendChatIdentity) -> Bool {
        replyPresentation?.id == id && isAuthenticated && userID == identity.userID
    }

    /// Re-sends threads whose last cloud save failed.
    func retrySync(_ pending: [AIscendChatThread]) {
        guard !pending.isEmpty, let userID else { return }
        Task { [repository, localStore] in
            for thread in pending {
                guard let saved = try? await repository.save(thread: thread, userID: userID) else { continue }
                await localStore.upsert(saved, needsSync: false, for: userID)
            }
        }
    }

    func activate(_ thread: AIscendChatThread, closeHistory: Bool = true) {
        stopReplyReveal()
        isDraftConversation = false
        draftThreadID = nil
        activeThreadID = thread.id
        activeTitle = thread.displayTitle
        currentCreatedAt = thread.createdAt
        messages = thread.messages

        if closeHistory {
            isHistoryPresented = false
        }

        scrollTrigger += 1
    }

    func upsert(_ thread: AIscendChatThread) {
        if let index = threads.firstIndex(where: { $0.id == thread.id }) {
            threads[index] = thread
        } else {
            threads.insert(thread, at: 0)
        }

        threads.sort { $0.updatedAt > $1.updatedAt }
    }

    func mergeQuota(repository: AIscendChatQuota, auth: AIscendChatQuota) -> AIscendChatQuota {
        var merged = repository

        merged.isPremium = premiumAccessManager.isPremium

        if merged.remainingChats == nil {
            merged.remainingChats = auth.remainingChats
        }

        if merged.monthlyLimit == nil {
            merged.monthlyLimit = auth.monthlyLimit
        }

        if merged.usedChats == nil {
            merged.usedChats = auth.usedChats
        }

        if merged.sourceDescription == nil {
            merged.sourceDescription = auth.sourceDescription
        }

        merged.trialEligible = repository.trialEligible || auth.trialEligible

        if !merged.isPremium, let threshold = configuration.fallbackFreeMonthlyLimit, merged.monthlyLimit == nil {
            merged.monthlyLimit = threshold
        }

        return merged
    }

    func refreshQuota(for identity: AIscendChatIdentity) async {
        async let repositoryQuota = repository.loadQuota(for: identity.email, userID: identity.userID)
        async let authQuota = service.loadAuthQuotaSnapshot()
        quota = mergeQuota(repository: await repositoryQuota, auth: await authQuota)
    }

    func ensureCanCreateNewChat() async -> Bool {
        guard let chatIdentity else {
            errorMessage = AIscendChatError.missingEmail.localizedDescription
            return false
        }

        if quota.isExhausted {
            errorMessage = AIscendChatError.quotaExhausted.localizedDescription
            isPremiumUpsellPresented = true
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return false
        }

        let canCreate = await repository.canCreateNewChat(
            userID: chatIdentity.userID,
            email: chatIdentity.email,
            isPremium: premiumAccessManager.isPremium
        )

        guard canCreate else {
            errorMessage = AIscendChatError.quotaExhausted.localizedDescription
            isPremiumUpsellPresented = true
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return false
        }

        return true
    }

    var canAnimateReply: Bool {
        isScreenVisible && !isHistoryPresented && !UIAccessibility.isReduceMotionEnabled
            && UIApplication.shared.applicationState == .active && !Task.isCancelled
    }

    /// Reveals an already received answer. The final line and the completion state land together.
    func revealAssistantMessage(_ answer: AIscendChatMessage) async {
        guard replyPresentation?.move(from: .received, to: .revealing, id: answer.id) == true else { return }
        fullRevealMessage = answer
        let lines = Self.revealLines(of: answer.text)
        let visible = lines.indices.filter { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }
        let budget = min(0.45, 4.0 / Double(max(1, visible.count)))

        for offset in visible.dropLast() {
            guard fullRevealMessage?.id == answer.id else { return }
            guard canAnimateReply, let index = messages.firstIndex(where: { $0.id == answer.id }) else {
                stopReplyReveal()
                return
            }
            withAnimation(.easeOut(duration: 0.28)) {
                messages[index].text = lines.prefix(offset + 1).joined(separator: "\n")
            }
            scrollTrigger += 1
            try? await Task.sleep(for: .seconds(min(budget, 0.12 + Double(lines[offset].count) * 0.003)))
        }

        guard fullRevealMessage?.id == answer.id else { return }
        finishReplyReveal(completed: canAnimateReply)
    }

    func finishReplyReveal(completed: Bool) {
        guard let answer = fullRevealMessage else { return }
        fullRevealMessage = nil
        guard replyPresentation?.move(from: .revealing, to: completed ? .completed : .received, id: answer.id) == true else { return }
        finishStep(.write, of: answer.id)
        guard let index = messages.firstIndex(where: { $0.id == answer.id }) else { return }
        messages[index] = answer
        scrollTrigger += 1
    }

    static func revealLines(of answer: String) -> [String] {
        answer.components(separatedBy: "\n")
    }

    func finishStep(_ kind: AIscendChatStep.Kind, of replyID: String) {
        guard let index = replySteps[replyID]?.firstIndex(where: { $0.kind == kind }) else { return }
        replySteps[replyID]?[index].finishedAt = .now
    }

    func showTransientNotice(_ notice: String) {
        transientNotice = notice
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            transientNotice = nil
        }
    }

    func beginReplyBackgroundTask() {
        endReplyBackgroundTask()
        replyBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "aiscend.chat.reply") { [weak self] in
            MainActor.assumeIsolated { self?.endReplyBackgroundTask() }
        }
    }

    func endReplyBackgroundTask() {
        guard replyBackgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(replyBackgroundTask)
        replyBackgroundTask = .invalid
    }

    /// Retries once when the connection dropped, which happens when iOS suspends the app
    /// mid-request and the user comes back.
    func sendWithRetry(message: String, identity: AIscendChatIdentity) async throws -> AIscendChatRAGResult {
        do {
            return try await service.sendQuery(message: message, email: identity.email, userID: identity.userID, filters: filters)
        } catch let error as URLError where [.networkConnectionLost, .timedOut, .notConnectedToInternet, .cancelled].contains(error.code) {
            try Task.checkCancellation()
            if UIApplication.shared.applicationState != .active {
                await waitUntilActive()
            }
            try Task.checkCancellation()
            return try await service.sendQuery(message: message, email: identity.email, userID: identity.userID, filters: filters)
        }
    }

    func waitUntilActive() async {
        for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
            return
        }
    }

    /// The reply landed while the user was elsewhere: tell them it's ready.
    func notifyReplyIfAway(answer: String, title: String) {
        let isForeground = UIApplication.shared.applicationState == .active
        guard !(isForeground && isScreenVisible) else { return }
        if isForeground {
            showTransientNotice("Cendi replied · saved in chat")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "Cendi replied"
        let preview = answer
            .replacingOccurrences(of: #"[#*_`>]"#, with: "", options: .regularExpression)
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? answer
        content.body = String(preview.prefix(140))
        content.sound = .default
        content.userInfo = ["deep_link": "aiscend://chat"]
        let request = UNNotificationRequest(identifier: "aiscend.chat.reply", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func userFacingMessage(for error: Error) -> String {
        if let chatError = error as? AIscendChatError {
            return chatError.localizedDescription
        }

        return error.localizedDescription
    }
}
