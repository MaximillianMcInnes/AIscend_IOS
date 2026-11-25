//
//  AIscendChatModels.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation

typealias AIscendChatFilters = [String: String]

struct AIscendChatIdentity: Equatable, Sendable {
    let userID: String
    let email: String?

    init?(userID: String?, email: String?) {
        let trimmedUserID = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedUserID.isEmpty else {
            return nil
        }

        let trimmedEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        self.userID = trimmedUserID
        self.email = trimmedEmail.isEmpty ? nil : trimmedEmail.lowercased()
    }

    var requestEmail: String {
        email ?? "\(userID)@private.aiscend.local"
    }
}

enum AIscendChatSender: String, Codable, Hashable {
    case bot
    case user
}

struct AIscendChatSource: Identifiable, Codable, Hashable {
    let label: String
    let title: String?
    let detail: String?
    let url: String?
    let type: String?

    var id: String {
        [
            title,
            label,
            detail,
            url,
            type
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: "|")
    }

    var displayTitle: String {
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedTitle.isEmpty {
            return trimmedTitle
        }

        return label
    }
}

struct AIscendChatMessage: Identifiable, Codable, Hashable {
    let id: String
    let sender: AIscendChatSender
    var text: String
    var sources: [AIscendChatSource]

    init(
        id: String = UUID().uuidString,
        sender: AIscendChatSender,
        text: String,
        sources: [AIscendChatSource] = []
    ) {
        self.id = id
        self.sender = sender
        self.text = text
        self.sources = sources
    }

    static func user(_ text: String) -> AIscendChatMessage {
        AIscendChatMessage(sender: .user, text: text)
    }

    static func bot(_ text: String, sources: [AIscendChatSource] = []) -> AIscendChatMessage {
        AIscendChatMessage(sender: .bot, text: text, sources: sources)
    }
}

struct AIscendChatThread: Identifiable, Equatable {
    let id: String
    let documentID: String?
    let email: String
    var title: String
    var messages: [AIscendChatMessage]
    var updatedAt: Date
    var createdAt: Date
    var sources: [AIscendChatSource]

    init(
        id: String? = nil,
        email: String,
        title: String,
        messages: [AIscendChatMessage],
        updatedAt: Date,
        createdAt: Date,
        sources: [AIscendChatSource] = []
    ) {
        self.documentID = id
        self.id = id ?? "draft-\(UUID().uuidString)"
        self.email = email
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
        self.createdAt = createdAt
        self.sources = sources
    }

    var displayTitle: String { historyTitle }

    var hasRenderableMessages: Bool {
        messages.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

enum AIscendChatGroupKey: String, CaseIterable, Codable {
    case today
    case yesterday
    case thisWeek
    case previous

    var title: String {
        switch self {
        case .today:
            "Today"
        case .yesterday:
            "Yesterday"
        case .thisWeek:
            "This Week"
        case .previous:
            "Previously"
        }
    }
}

struct AIscendChatHistorySection: Identifiable, Equatable {
    let key: AIscendChatGroupKey
    let threads: [AIscendChatThread]

    var id: String { key.rawValue }
}

enum AIscendChatWorkspaceState: Equatable {
    case signedOut
    case loading
    case empty
    case draft
    case recovery
    case conversation

    static func resolve(
        isAuthenticated: Bool,
        isBootstrapping: Bool,
        threads: [AIscendChatThread],
        messages: [AIscendChatMessage],
        prefersFreshConversation: Bool
    ) -> AIscendChatWorkspaceState {
        if !isAuthenticated {
            return .signedOut
        }

        if messages.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return .conversation
        }

        if prefersFreshConversation {
            return .draft
        }

        if isBootstrapping {
            return .loading
        }

        if threads.contains(where: \.hasRenderableMessages) || !threads.isEmpty {
            return .recovery
        }

        return .empty
    }
}

struct AIscendChatQuota: Equatable {
    var isPremium: Bool
    var remainingChats: Int?
    var monthlyLimit: Int?
    var usedChats: Int?
    var trialEligible: Bool
    var sourceDescription: String?

    init(
        isPremium: Bool = false,
        remainingChats: Int? = nil,
        monthlyLimit: Int? = nil,
        usedChats: Int? = nil,
        trialEligible: Bool = false,
        sourceDescription: String? = nil
    ) {
        self.isPremium = isPremium
        self.remainingChats = remainingChats
        self.monthlyLimit = monthlyLimit
        self.usedChats = usedChats
        self.trialEligible = trialEligible
        self.sourceDescription = sourceDescription
    }

    static let unknown = AIscendChatQuota()

    var isLow: Bool {
        guard !isPremium, let remainingChats else {
            return false
        }

        return remainingChats <= 3
    }

    var isExhausted: Bool {
        guard !isPremium, let remainingChats else {
            return false
        }

        return remainingChats <= 0
    }

    var shouldShowUpsell: Bool {
        !isPremium && (isLow || isExhausted)
    }

    var headline: String {
        if isPremium {
            return "Premium access active"
        }

        if isExhausted {
            return "Unlock more advisor conversations with Premium"
        }

        if let remainingChats {
            return "\(remainingChats) chats left this month"
        }

        return "Limited monthly advisor access"
    }

    var detail: String {
        if isPremium {
            return "Unlimited advisor conversations, priority access, and a cleaner runway for longer sessions."
        }

        if isExhausted {
            return "Continue with unlimited chats and faster responses through Premium."
        }

        if let remainingChats, remainingChats <= 3 {
            return "Keep the conversation open with unlimited advisor chats through Premium."
        }

        if let monthlyLimit, let usedChats {
            return "\(usedChats) of \(monthlyLimit) monthly chats used."
        }

        return "Free access is active with monthly chat limits."
    }

    var compactLabel: String {
        if isPremium {
            return "Unlimited"
        }

        if let remainingChats {
            return "\(max(remainingChats, 0)) left"
        }

        return "Limited"
    }
}

struct AIscendChatRAGResult: Equatable {
    let answer: String
    let usedContext: String?
    let sources: [AIscendChatSource]
}

enum AIscendChatError: LocalizedError, Equatable {
    case notAuthenticated
    case missingEmail
    case missingBackendBaseURL
    case invalidResponse
    case firestoreUnavailable
    case quotaExhausted
    case backend(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            "Sign in to access your private advisor conversations."
        case .missingEmail:
            "AIscend could not resolve a signed-in identity for chat."
        case .missingBackendBaseURL:
            "Add `AISCEND_CHATBOT_API_URL` to the app configuration before calling the advisor backend."
        case .invalidResponse:
            "The advisor returned an unreadable response. Please try again."
        case .firestoreUnavailable:
            "Firestore is not linked in this build, so chat history cannot load."
        case .quotaExhausted:
            "Free users get one saved chat. Upgrade to start another conversation."
        case .backend(let message):
            message
        }
    }
}

struct AIscendChatConfiguration {
    let apiBaseURL: URL?
    let backendBaseURL: URL?
    let premiumURL: URL?
    let scanAnalyzePath: String
    let chatCollectionCandidates: [String]
    let quotaCollectionCandidates: [String]
    let lowQuotaThreshold: Int
    let fallbackFreeMonthlyLimit: Int?

    static let live = AIscendChatConfiguration(
        apiBaseURL: urlValue(for: ["API_BASE_URL", "AISCEND_API_BASE_URL"]),
        backendBaseURL: urlValue(for: ["RAG_BASE_URL", "AISCEND_RAG_BASE_URL", "AISCEND_CHATBOT_API_URL", "AISCEND_API_BASE_URL"]),
        premiumURL: urlValue(for: "AISCEND_PREMIUM_URL"),
        scanAnalyzePath: stringValue(for: "AISCEND_SCAN_ANALYZE_PATH") ?? "api/face_scan",
        chatCollectionCandidates: uniqueValues(
            [
                "CHATBOT_CHATS"
            ]
        ),
        quotaCollectionCandidates: uniqueValues(
            [
                "Users"
            ]
        ),
        lowQuotaThreshold: intValue(for: "AISCEND_LOW_QUOTA_THRESHOLD") ?? 3,
        fallbackFreeMonthlyLimit: intValue(for: "AISCEND_FREE_MONTHLY_CHAT_LIMIT")
    )

    private static func stringValue(for key: String) -> String? {
        if let environmentValue = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !environmentValue.isEmpty
        {
            return environmentValue
        }

        if let infoValue = Bundle.main.object(forInfoDictionaryKey: key) as? String {
            let trimmed = infoValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        return nil
    }

    private static func intValue(for key: String) -> Int? {
        if let stringValue = stringValue(for: key) {
            return Int(stringValue)
        }

        if let numericValue = Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber {
            return numericValue.intValue
        }

        return nil
    }

    private static func urlValue(for keys: [String]) -> URL? {
        for key in keys {
            if let url = urlValue(for: key) {
                return url
            }
        }

        return nil
    }

    private static func urlValue(for key: String) -> URL? {
        guard let rawValue = stringValue(for: key) else {
            return nil
        }

        return URL(string: rawValue)
    }

    private static func uniqueValues(_ values: [String?]) -> [String] {
        var seen = Set<String>()
        var results: [String] = []

        for value in values.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }) where !value.isEmpty {
            if seen.insert(value).inserted {
                results.append(value)
            }
        }

        return results
    }
}

enum AIscendChatTitleBuilder {
    static let untitledFallback = "New Conversation"

    static func title(from firstUserMessage: String) -> String {
        let cleaned = firstUserMessage
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else {
            return untitledFallback
        }

        let words = cleaned.split(separator: " ").map(String.init)
        let joinedWords = words.prefix(8).joined(separator: " ")
        let bounded = String(joinedWords.prefix(54)).trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned == bounded || (words.count <= 7 && cleaned.count <= 54) {
            return cleaned
        }

        return "\(bounded)…"
    }
}

enum AIscendChatGrouping {
    static func sections(
        from threads: [AIscendChatThread],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [AIscendChatHistorySection] {
        let grouped = Dictionary(grouping: threads.sorted { $0.updatedAt > $1.updatedAt }) { thread in
            key(for: thread.updatedAt, now: now, calendar: calendar)
        }

        return AIscendChatGroupKey.allCases.compactMap { key in
            guard let threads = grouped[key], !threads.isEmpty else {
                return nil
            }

            return AIscendChatHistorySection(key: key, threads: threads)
        }
    }

    static func key(
        for date: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> AIscendChatGroupKey {
        if calendar.isDate(date, inSameDayAs: now) {
            return .today
        }

        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday)
        {
            return .yesterday
        }

        if let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
           date >= weekAgo
        {
            return .thisWeek
        }

        return .previous
    }
}

/// One honest stage of a reply. The backend answers in one response, so these are the
/// stages the app can actually see: the question going out, the web search wait, and
/// the answer being laid out.
struct AIscendChatStep: Identifiable, Equatable {
    enum Kind: String { case read, search, write }

    let kind: Kind
    var detail: String
    var startedAt: Date = .now
    var finishedAt: Date?

    var id: String { kind.rawValue }
    var isRunning: Bool { finishedAt == nil }

    var title: String {
        switch (kind, isRunning) {
        case (.read, true): "Preparing your question"
        case (.read, false): "Question ready"
        case (.search, true): "Waiting for Cendi"
        case (.search, false): "Reply received"
        case (.write, true): "Showing your answer"
        case (.write, false): "Answer ready"
        }
    }
}

/// 2–3 next questions that fit the answer just given, so the user can keep going in one tap.
enum AIscendChatFollowUps {
    private static let rules: [(keywords: [String], prompt: String)] = [
        (["cleanser", "moisturi", "spf", "sunscreen", "serum", "retinol", "niacinamide", "acid"], "Which products fit a small budget?"),
        (["morning", "evening", "night", "routine", "daily"], "Turn this into a daily plan"),
        (["sleep", "bedtime", "winddown", "melatonin"], "Make me a wind-down routine"),
        (["workout", "gym", "training", "lift", "cardio", "exercise"], "Make it a weekly workout plan"),
        (["protein", "calorie", "diet", "meal", "eat", "food"], "What should I eat tomorrow?"),
        (["hair", "haircut", "beard", "hairstyle"], "What style suits my face shape?"),
        (["jaw", "posture", "mewing", "neck"], "How long until I see a difference?"),
        (["acne", "breakout", "spot", "pimple", "redness"], "What if it gets worse?")
    ]

    static func suggestions(question: String, answer: String, limit: Int = 3) -> [String] {
        let words = (question + " " + answer).lowercased().split { !$0.isLetter && !$0.isNumber }
        var picks: [String] = []
        for rule in rules where rule.keywords.contains(where: { keyword in words.contains(where: { $0.hasPrefix(keyword) }) }) {
            picks.append(rule.prompt)
        }
        // A long answer earns a short version; otherwise ask what to do first.
        picks.append(answer.count > 700 ? "Give me the short version" : "What should I do first?")
        picks.append("Explain it simpler")
        var seen = Set<String>()
        return Array(picks.filter { seen.insert($0).inserted }.prefix(limit))
    }
}

extension AIscendChatThread {
    /// Title for the history list: the saved one, else the first question.
    var historyTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed != AIscendChatTitleBuilder.untitledFallback { return trimmed }
        if let first = messages.first(where: { $0.sender == .user })?.text { return AIscendChatTitleBuilder.title(from: first) }
        return AIscendChatTitleBuilder.untitledFallback
    }

    /// One plain line for the history list: Cendi's latest reply without markdown, or the
    /// question still waiting for one.
    var historySnippet: String? {
        guard let message = messages.last(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        let plain = AIscendChatAnswerCleaner.clean(message.text)
            .replacingOccurrences(of: #"(?m)^\s*(#+|[-*•–]|\d+[.)])\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[*_`>#]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else { return nil }
        return message.sender == .user ? "You: \(plain)" : plain
    }

    /// Time for today, then "Yesterday", the weekday, or the date.
    func historyDateLabel(now: Date = .now, calendar: Calendar = .current) -> String {
        switch AIscendChatGrouping.key(for: updatedAt, now: now, calendar: calendar) {
        case .today: updatedAt.formatted(date: .omitted, time: .shortened)
        case .yesterday: "Yesterday"
        case .thisWeek: updatedAt.formatted(.dateTime.weekday(.abbreviated))
        case .previous: updatedAt.formatted(.dateTime.day().month(.abbreviated))
        }
    }
}
