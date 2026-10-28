//
//  AIscendChatSupportViews.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

enum AIscendChatPalette {
    static let userBubble = LinearGradient(
        colors: [
            AIscendTheme.Colors.accentGlow,
            AIscendTheme.Colors.accentSoft,
            AIscendTheme.Colors.accentPrimary
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let assistantBubble = LinearGradient(
        colors: [
            AIscendTheme.Colors.surfaceGlass.opacity(0.96),
            AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let chrome = LinearGradient(
        colors: [
            AIscendTheme.Colors.surfaceGlass.opacity(0.96),
            AIscendTheme.Colors.surfaceMuted.opacity(0.98)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let surfaceBorder = LinearGradient(
        colors: [
            Color.white.opacity(0.14),
            AIscendTheme.Colors.accentGlow.opacity(0.18),
            Color.white.opacity(0.05)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGlow = RadialGradient(
        colors: [
            AIscendTheme.Colors.accentGlow.opacity(0.22),
            AIscendTheme.Colors.accentCyan.opacity(0.08),
            .clear
        ],
        center: .topTrailing,
        startRadius: 16,
        endRadius: 340
    )
}

struct AIscendChatGlassCard: ViewModifier {
    let cornerRadius: CGFloat
    let glowOpacity: Double

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AIscendChatPalette.chrome)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(Color.white.opacity(0.03))
                            .blur(radius: 24)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AIscendChatPalette.surfaceBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.34), radius: 22, x: 0, y: 12)
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(glowOpacity), radius: 28, x: 0, y: 0)
    }
}

extension View {
    func aiscendChatGlassCard(cornerRadius: CGFloat = 28, glowOpacity: Double = 0.08) -> some View {
        modifier(AIscendChatGlassCard(cornerRadius: cornerRadius, glowOpacity: glowOpacity))
    }
}

struct AIscendBlurView: UIViewRepresentable {
    var style: UIBlurEffect.Style = .systemUltraThinMaterialDark

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        uiView.effect = UIBlurEffect(style: style)
    }
}

/// Strips the bits of a backend answer that shouldn't reach the user: source lists,
/// citation markers, raw links and escaped newlines.
enum AIscendChatAnswerCleaner {
    static func clean(_ raw: String) -> String {
        var text = raw
        // Some answers arrive with escaped newlines, which render as one merged paragraph.
        if !text.contains("\n"), text.contains("\\n") {
            text = text.replacingOccurrences(of: "\\n", with: "\n")
        }
        text = text.replacingOccurrences(of: "\r\n", with: "\n")

        // Drop a trailing "Sources:" / "References:" section and everything after it.
        let lines = text.components(separatedBy: "\n")
        if let cut = lines.firstIndex(where: isSourcesHeading) {
            text = lines[..<cut].joined(separator: "\n")
        }

        let replacements: [(String, String)] = [
            (#"【[^】]*】"#, ""),                                   // 【4:0†source】
            (#"\[\^?\d+(?:\s*[,–-]\s*\d+)*\]"#, ""),                // [1], [^2], [1, 3]
            (#"\(\s*(?:source|sources|via)\s*:[^)]*\)"#, ""),       // (Source: …)
            (#"\[([^\]]+)\]\((?:https?://|www\.)[^)]*\)"#, "$1"),   // [text](url) → text
            (#"\(\s*(?:https?://|www\.)[^)\s]*\s*\)"#, ""),         // (https://…)
            (#"<?(?:https?://|www\.)[^\s>)]+>?"#, ""),              // bare links
            (#"[ \t]+([.,;:!?])"#, "$1"),                           // space left before punctuation
            (#"[ \t]{2,}"#, " "),
            (#"\n{3,}"#, "\n\n")
        ]
        for (pattern, template) in replacements {
            text = text.replacingOccurrences(of: pattern, with: template, options: [.regularExpression, .caseInsensitive])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isSourcesHeading(_ line: String) -> Bool {
        let stripped = line
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#*_ :-"))
            .lowercased()
        return ["sources", "source", "references", "citations", "further reading", "sources used"].contains(stripped)
    }
}

/// Renders a chat answer block by block. SwiftUI's `Text` drops markdown block structure,
/// which ran headings, lists and paragraphs together, so each block gets its own view and
/// only inline styling (bold, italics, code) goes through `AttributedString`.
struct AIscendChatMarkdownText: View {
    let text: String
    let color: Color

    init(text: String, color: Color = AIscendTheme.Colors.textPrimary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(AIscendChatBlock.parse(text).enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .foregroundStyle(color)
        .multilineTextAlignment(.leading)
        .textSelection(.enabled)
        .tint(AIscendTheme.Colors.accentGlow)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: AIscendChatBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            inline(content)
                .font(.system(size: level <= 2 ? 18 : 16, weight: .bold, design: .rounded))
                .padding(.top, 2)
        case .paragraph(let content):
            inline(content)
                .font(.system(size: 16))
                .lineSpacing(4)
        case .bullet(let content):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle()
                    .fill(AIscendTheme.Colors.accentGlow)
                    .frame(width: 6, height: 6)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                inline(content)
                    .font(.system(size: 16))
                    .lineSpacing(4)
            }
            .padding(.leading, 2)
        case .numbered(let number, let content):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number).")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .monospacedDigit()
                    .frame(minWidth: 20, alignment: .trailing)
                inline(content)
                    .font(.system(size: 16))
                    .lineSpacing(4)
            }
        case .code(let content):
            Text(content)
                .font(.system(size: 14, design: .monospaced))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.3)))
        case .divider:
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
                .padding(.vertical, 2)
        }
    }

    private func inline(_ content: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: content,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace,
                failurePolicy: .returnPartiallyParsedIfPossible
            )
        ) {
            return Text(attributed)
        }
        return Text(content)
    }
}

enum AIscendChatBlock: Equatable {
    case heading(level: Int, String)
    case paragraph(String)
    case bullet(String)
    case numbered(Int, String)
    case code(String)
    case divider

    static func parse(_ raw: String) -> [AIscendChatBlock] {
        var blocks: [AIscendChatBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func flushParagraph() {
            let joined = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { blocks.append(.paragraph(joined)) }
            paragraph = []
        }

        for rawLine in raw.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                if let open = code {
                    blocks.append(.code(open.joined(separator: "\n")))
                    code = nil
                } else {
                    flushParagraph()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(rawLine)
                continue
            }

            if line.isEmpty {
                flushParagraph()
            } else if let heading = headingMatch(line) {
                flushParagraph()
                blocks.append(heading)
            } else if ["---", "***", "___"].contains(line) {
                flushParagraph()
                blocks.append(.divider)
            } else if let bullet = bulletContent(line) {
                flushParagraph()
                blocks.append(.bullet(bullet))
            } else if let (number, content) = numberedContent(line) {
                flushParagraph()
                blocks.append(.numbered(number, content))
            } else {
                paragraph.append(line)
            }
        }
        if let open = code { blocks.append(.code(open.joined(separator: "\n"))) }
        flushParagraph()
        return blocks
    }

    private static func headingMatch(_ line: String) -> AIscendChatBlock? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        if (1...6).contains(hashes), line.dropFirst(hashes).first == " " {
            return .heading(level: hashes, String(line.dropFirst(hashes + 1)).trimmingCharacters(in: .whitespaces))
        }
        // A line that is only bold text reads as a section heading.
        if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4,
           !line.dropFirst(2).dropLast(2).contains("**") {
            let inner = String(line.dropFirst(2).dropLast(2)).trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            return inner.count <= 60 ? .heading(level: 3, inner) : nil
        }
        return nil
    }

    private static func bulletContent(_ line: String) -> String? {
        for marker in ["- ", "* ", "• ", "– "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func numberedContent(_ line: String) -> (Int, String)? {
        let digits = line.prefix(while: \.isNumber)
        guard !digits.isEmpty, digits.count <= 3, let number = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let marker = rest.first, marker == "." || marker == ")", rest.dropFirst().first == " " else { return nil }
        return (number, String(rest.dropFirst(2)).trimmingCharacters(in: .whitespaces))
    }
}

/// Shown while a reply is coming: the coach searches the web first, which takes ~15s.
struct AIscendChatSearchingIndicator: View {
    let startedAt: Date
    static let expectedSeconds: Double = 15

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startedAt))
            // Eases towards 95% so the bar never sits "full" while still waiting.
            let progress = min(0.95, 1 - exp(-elapsed / (Self.expectedSeconds * 0.6)))
            let remaining = Int((Self.expectedSeconds - elapsed).rounded(.up))

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                    Text(elapsed < 4 ? "Searching the web…" : elapsed < 10 ? "Reading sources…" : "Writing your answer…")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .contentTransition(.opacity)
                    Spacer(minLength: 8)
                    Text(remaining > 0 ? "~\(remaining)s" : "Almost done")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            .frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 4)
                .animation(.linear(duration: 0.25), value: progress)

                Text("We search the web for an up-to-date answer. This usually takes about 15 seconds — you can leave this screen and we'll save the reply.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: 300, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Searching the web. This usually takes about 15 seconds.")
    }
}

struct AIscendChatTypingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.88))
                        .frame(width: 8, height: 8)
                        .scaleEffect(animate ? 1 : 0.58)
                        .opacity(animate ? 1 : 0.42)
                        .animation(
                            .easeInOut(duration: 0.72)
                            .repeatForever()
                            .delay(Double(index) * 0.14),
                            value: animate
                        )
                }
            }

            Text("Thinking")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .onAppear {
            animate = !reduceMotion
        }
    }
}

struct AIscendChatBootOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.36)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendBrandMark(size: 52)

                AIscendBadge(
                    title: "Private advisor",
                    symbol: "sparkles.rectangle.stack.fill",
                    style: .accent
                )

                AIscendLoadingIndicator()

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Preparing your secure chat workspace")
                        .aiscendTextStyle(.sectionTitle)

                    Text("AIscend is restoring recent conversations, validating quota, and loading the current advisor context.")
                        .aiscendTextStyle(.body)
                }
            }
            .padding(AIscendTheme.Spacing.xLarge)
            .frame(maxWidth: 440, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(AIscendChatPalette.chrome)
                    .overlay(AIscendChatPalette.heroGlow.clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(AIscendChatPalette.surfaceBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.46), radius: 36, x: 0, y: 18)
            .padding(AIscendTheme.Spacing.screenInset)
        }
    }
}

struct AIscendChatTransientToast: View {
    let text: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))

            Text(text)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.secondaryBackground.opacity(0.96))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 16, x: 0, y: 10)
    }
}

struct AIscendChatEmptyState: View {
    let onStart: () -> Void
    let onPromptTap: (String) -> Void

    private let topics: [(title: String, symbol: String, prompt: String)] = [
        ("Skin", "drop.fill", "Build me a simple skincare routine for clearer skin."),
        ("Jawline", "face.smiling", "What actually helps define my jawline?"),
        ("Style", "tshirt.fill", "What colours and haircut suit my face?"),
        ("Routine", "checklist", "What should I focus on this week to improve fastest?"),
        ("Hair", "comb.fill", "How do I get better hair texture and volume?"),
        ("Confidence", "bolt.heart.fill", "How do I look more confident in photos?")
    ]

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendCoachAvatar(size: 58, isThinking: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hey, I’m your coach")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Ask me anything about your glow-up. Your messages and scan context are sent to AIscend's servers to write answers, which can be wrong and aren't medical advice.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("PICK A TOPIC")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(topics, id: \.title) { topic in
                    Button {
                        AIscendHaptics.selection()
                        onPromptTap(topic.prompt)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: topic.symbol)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            Text(topic.title)
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Text(topic.prompt)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72)))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                }
            }

            Button(action: onStart) {
                AIscendButtonLabel(title: "Ask my own question", leadingSymbol: "square.and.pencil")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendChatGlassCard(cornerRadius: 30, glowOpacity: 0.12)
    }
}

struct AIscendChatDraftState: View {
    let hasHistory: Bool
    let onOpenHistory: () -> Void
    let onPromptTap: (String) -> Void

    private let prompts = [
        "Give me the highest-leverage looksmaxing moves for the next 30 days.",
        "What should I improve first based on presentation and consistency?",
        "Turn my current routine into a sharper daily plan."
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendBadge(
                title: "New chat",
                symbol: "square.and.pencil",
                style: .accent
            )

            AIscendSectionHeader(
                title: "Start a fresh conversation",
                subtitle: hasHistory
                ? "Your previous chats are still loading quietly in the background and stay available from History whenever you want them."
                : "Ask for strategy, analysis, or the next best move. The advisor is ready as soon as you send."
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                ForEach(prompts, id: \.self) { prompt in
                    Button {
                        onPromptTap(prompt)
                    } label: {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)

                            Text(prompt)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .padding(.vertical, AIscendTheme.Spacing.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if hasHistory {
                Button(action: onOpenHistory) {
                    AIscendButtonLabel(title: "Open history", leadingSymbol: "sidebar.left")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .aiscendChatGlassCard(cornerRadius: 30, glowOpacity: 0.12)
    }
}

struct AIscendChatHistoryRecoveryState: View {
    let onOpenHistory: () -> Void
    let onStartNew: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendBadge(
                title: "History found",
                symbol: "clock.arrow.circlepath",
                style: .accent
            )

            AIscendSectionHeader(
                title: "Your previous chats are available",
                subtitle: "AIscend found conversation history, but the current thread is not loaded into the main chat view yet. Open history to jump back in, or start fresh."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onOpenHistory) {
                    AIscendButtonLabel(title: "Open history", leadingSymbol: "sidebar.left")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onStartNew) {
                    AIscendButtonLabel(title: "New chat", leadingSymbol: "plus")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .aiscendChatGlassCard(cornerRadius: 30, glowOpacity: 0.12)
    }
}

struct AIscendChatPremiumUpsellSheet: View {
    let premiumURL: URL?
    let onDismiss: () -> Void
    let trialEligible: Bool
    private let presentation: AIScendPremiumPaywallPresentation

    @MainActor
    init(
        premiumURL: URL?,
        onDismiss: @escaping () -> Void,
        trialEligible: Bool = false
    ) {
        self.premiumURL = premiumURL
        self.onDismiss = onDismiss
        self.trialEligible = trialEligible
        self.presentation = PaywallRouter.shared.makePresentation(
            feature: .chatQuota,
            placement: .aiCoachLimit,
            source: "chat_premium_upsell"
        )
    }

    var body: some View {
        AIScendPremiumPaywallView(
            presentation: presentation,
            onDismiss: onDismiss,
            onPurchase: { productID in
                await PremiumAccessManager.shared.purchase(productID: productID)
            },
            onRestore: {
                await PremiumAccessManager.shared.restorePurchases()
            }
        )
        .onAppear { _ = trialEligible }
    }
}
