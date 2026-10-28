//
//  AIscendChatViewModel.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import Observation
import UIKit
import UserNotifications

@MainActor
@Observable
final class AIscendChatViewModel {
    var draft: String = ""
    var messages: [AIscendChatMessage] = []
    var threads: [AIscendChatThread] = []
    var quota: AIscendChatQuota = .unknown
    var isBootstrapping: Bool = false
    var isSending: Bool = false
    var isAwaitingReply: Bool = false
    /// When the current question was sent; drives the ~15s web search countdown.
    var replyStartedAt: Date?
    /// Set by the screen. While false (other tab, app in background) replies skip the
    /// typing animation and a finished reply posts a notification instead.
    var isScreenVisible: Bool = false
    var isHistoryPresented: Bool = false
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
    @ObservationIgnored private var draftThreadID: String?
    @ObservationIgnored private var replyBackgroundTask: UIBackgroundTaskIdentifier = .invalid

    private static var sharedInstance: AIscendChatViewModel?

    /// One chat for the whole app, so switching tabs mid-reply keeps the request, the
    /// "searching" state and the answer instead of starting a fresh screen.
    static func shared(session: AuthSessionStore) -> AIscendChatViewModel {
        if let sharedInstance { return sharedInstance }
        let model = AIscendChatViewModel(session: session)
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
            return "Private Advisor"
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
            isAwaitingReply = false
            isSending = false
            return
        }

        guard force || loadedIdentityKey != identityKey else {
            return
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

        guard !trimmedDraft.isEmpty else {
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
        isAwaitingReply = true
        replyStartedAt = .now

        // Keep the request alive for a while if the user leaves the app mid-reply.
        beginReplyBackgroundTask()
        defer { endReplyBackgroundTask() }

        if currentCreatedAt == nil {
            currentCreatedAt = .now
        }

        if activeThreadID == nil, draftThreadID == nil {
            draftThreadID = AIscendChatThreadID.make()
        }
        let threadID = activeThreadID ?? draftThreadID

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
        await saveLocally(pendingSnapshot, needsSync: true)

        do {
            let result = try await sendWithRetry(
                message: trimmedDraft,
                identity: chatIdentity
            )
            let answer = AIscendChatAnswerCleaner.clean(result.answer)
            AnalyticsManager.log(.aiCoachMessageSent, parameters: [
                "conversation_state": isCreatingNewThread ? "new" : "existing"
            ])

            isAwaitingReply = false
            replyStartedAt = nil

            let assistantID = UUID().uuidString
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
                title: activeTitle,
                messages: messages.filter { $0.id != assistantID } + [assistantMessage],
                updatedAt: .now,
                createdAt: currentCreatedAt ?? .now,
                sources: []
            )
            await saveLocally(snapshot, needsSync: true)
            upsert(snapshot)
            let remoteSave = Task { [repository, userID] in
                try await repository.save(thread: snapshot, userID: userID)
            }

            // Only animate into the screen if it still shows this conversation.
            if viewingThread(threadID) {
                let isForeground = UIApplication.shared.applicationState == .active
                messages.append(
                    AIscendChatMessage(
                        id: assistantID,
                        sender: .bot,
                        text: isScreenVisible && isForeground ? "" : answer,
                        sources: []
                    )
                )
                if activeThreadID == nil {
                    activeThreadID = threadID
                    draftThreadID = nil
                }
                scrollTrigger += 1

                if isScreenVisible && isForeground {
                    await revealAssistantMessage(
                        answer: answer,
                        sources: [],
                        assistantMessageID: assistantID
                    )
                }
            }
            notifyReplyIfAway(answer: answer, title: snapshot.displayTitle)

            do {
                let savedThread = try await remoteSave.value
                await saveLocally(savedThread, needsSync: false)
                upsert(savedThread)
                if viewingThread(savedThread.id) {
                    activeThreadID = savedThread.id
                    activeTitle = savedThread.displayTitle
                }
            } catch {
                showTransientNotice("Saved on this device · will sync")
            }

            await refreshQuota(for: chatIdentity)
            let referralViewModel = ReferralViewModel()
            await referralViewModel.activateAfterFirstChatIfNeeded()

            isSending = false
        } catch {
            isAwaitingReply = false
            replyStartedAt = nil
            isSending = false
            // Undo the early save of the unanswered question.
            if let userID {
                if let previousLocalThread {
                    await localStore.restore(previousLocalThread, for: userID)
                } else if let threadID {
                    await localStore.remove(threadID: threadID, for: userID)
                }
            }
            // Nothing was answered: take the question back off screen and put it in the
            // composer, so one tap resends it instead of it being lost.
            messages.removeAll { $0.id == userMessage.id }
            if messages.isEmpty {
                activeTitle = AIscendChatTitleBuilder.untitledFallback
                isDraftConversation = true
            }
            if draft.isEmpty {
                draft = trimmedDraft
            }
            errorMessage = userFacingMessage(for: error)
        }
    }

    func copiedAssistantMessage() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        showTransientNotice("Copied")
    }

    func clearError() {
        errorMessage = nil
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

    func saveLocally(_ thread: AIscendChatThread, needsSync: Bool) async {
        guard let userID else { return }
        await localStore.upsert(thread, needsSync: needsSync, for: userID)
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

    func revealAssistantMessage(
        answer: String,
        sources: [AIscendChatSource],
        assistantMessageID: String
    ) async {
        let segments = revealSegments(for: answer)
        var revealedText = ""

        for segment in segments {
            revealedText.append(segment)

            guard let messageIndex = messages.firstIndex(where: { $0.id == assistantMessageID }) else {
                continue
            }

            messages[messageIndex].text = revealedText
            scrollTrigger += 1

            try? await Task.sleep(nanoseconds: 24_000_000)
        }

        if let messageIndex = messages.firstIndex(where: { $0.id == assistantMessageID }) {
            messages[messageIndex].text = answer
            messages[messageIndex].sources = sources
        }

        scrollTrigger += 1
    }

    func revealSegments(for answer: String) -> [String] {
        let characters = Array(answer)
        guard !characters.isEmpty else {
            return []
        }

        var segments: [String] = []
        var index = 0

        while index < characters.count {
            let chunkSize = index < 120 ? 12 : 24
            let upperBound = min(index + chunkSize, characters.count)
            let chunk = String(characters[index..<upperBound])
            segments.append(chunk)
            index = upperBound
        }

        return segments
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
            if UIApplication.shared.applicationState != .active {
                await waitUntilActive()
            }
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
            showTransientNotice("Coach replied · saved in chat")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "Your coach replied"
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
