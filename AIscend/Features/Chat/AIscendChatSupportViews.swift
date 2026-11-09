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

    static let assistantBubble = AIscendTheme.Colors.surfaceHighlight.opacity(0.78)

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
                            .fill(AIscendTheme.Colors.accentPrimary.opacity(glowOpacity))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AIscendChatPalette.surfaceBorder, lineWidth: 1)
            )
    }
}

extension View {
    func aiscendChatGlassCard(cornerRadius: CGFloat = 28, glowOpacity: Double = 0.08) -> some View {
        modifier(AIscendChatGlassCard(cornerRadius: cornerRadius, glowOpacity: glowOpacity))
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
            ForEach(Array(AIscendChatBlock.cachedBlocks(for: text).enumerated()), id: \.offset) { _, block in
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

    /// Regex cleaning + parsing ran on every bubble for every frame of a streaming reply.
    /// shortcut: unbounded-ish cache, cleared at 200 entries; fine for a chat screen.
    @MainActor private static var cache: [String: [AIscendChatBlock]] = [:]

    @MainActor static func cachedBlocks(for raw: String) -> [AIscendChatBlock] {
        if let hit = cache[raw] { return hit }
        let blocks = parse(AIscendChatAnswerCleaner.clean(raw))
        if cache.count > 200 { cache.removeAll(keepingCapacity: true) }
        cache[raw] = blocks
        return blocks
    }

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

/// Shown while a reply is coming: Cendi searches the web first, which takes ~15s.
struct AIscendChatSearchingIndicator: View {
    let startedAt: Date
    static let expectedSeconds: Double = 15

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CendiView(mood: .thinking, size: 34, state: .thinking, isInteractive: false)

            // 4 updates a second is plenty for a label and a bar.
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(startedAt))
                // Eases towards 95% so the bar never sits "full" while still waiting.
                let progress = min(0.95, 1 - exp(-elapsed / (Self.expectedSeconds * 0.6)))
                let remaining = Int((Self.expectedSeconds - elapsed).rounded(.up))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(elapsed < 4 ? "Looking it up for you…" : elapsed < 10 ? "Reading what I found…" : "Writing your answer…")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .contentTransition(.opacity)
                        Spacer(minLength: 8)
                        Text(remaining > 0 ? "~\(remaining)s" : "Almost done")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .monospacedDigit()
                    }

                    SwiftUI.ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(AIscendTheme.Colors.accentGlow)

                    Text("I check the web so the answer is up to date. You can leave, I'll save the reply.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
                        .fill(AIscendChatPalette.assistantBubble)
                )
            }
            .frame(maxWidth: 290, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Cendi is searching the web. This usually takes about 15 seconds.")
    }
}

struct AIscendChatBootOverlay: View {
    var body: some View {
        ZStack {
            AIscendTheme.Colors.appBackground.opacity(0.9)
                .ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                CendiView(mood: .thinking, size: 96, state: .thinking, isInteractive: false)
                Text("Grabbing your chats…")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading your chats")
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
    }
}

/// First thing on a fresh chat: Cendi says hi and offers a few starting points.
struct AIscendChatEmptyState: View {
    let onPromptTap: (String) -> Void

    private let topics: [(title: String, symbol: String, prompt: String)] = [
        ("Skin", "drop.fill", "Build me a simple skincare routine for clearer skin."),
        ("Jawline", "face.smiling", "What actually helps define my jawline?"),
        ("Style", "tshirt.fill", "What colours and haircut suit my face?"),
        ("This week", "checklist", "What should I focus on this week to improve fastest?"),
        ("Hair", "comb.fill", "How do I get better hair texture and volume?"),
        ("Photos", "camera.fill", "How do I look more confident in photos?")
    ]

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: AIscendTheme.Spacing.small) {
                CendiView(mood: .happy, size: 112, wavesOnAppear: true)

                Text("Hey, I'm Cendi")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("Ask me anything about your skin, face, hair or routine.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, AIscendTheme.Spacing.large)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(topics, id: \.title) { topic in
                    Button {
                        AIscendHaptics.selection()
                        onPromptTap(topic.prompt)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: topic.symbol)
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                Text(topic.title)
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            }
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            Text(topic.prompt)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .lineLimit(2, reservesSpace: true)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                }
            }

            // Kept: tells people what leaves the device and that answers aren't medical advice.
            Text("Messages and scan context go to AIscend's servers to write answers. Answers can be wrong and aren't medical advice.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
