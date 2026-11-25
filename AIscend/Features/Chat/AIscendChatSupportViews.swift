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
    let visibleBlockCount: Int

    init(text: String, color: Color = AIscendTheme.Colors.textPrimary, visibleBlockCount: Int = .max) {
        self.text = text
        self.color = color
        self.visibleBlockCount = visibleBlockCount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(AIscendChatBlock.cachedBlocks(for: text).prefix(visibleBlockCount).enumerated()), id: \.offset) { _, block in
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

/// The client-observed stages of one reply: open while awaiting the response, folded
/// into a one-line summary once the answer starts landing. Each stage opens on its own.
struct AIscendChatStepsView: View {
    let steps: [AIscendChatStep]

    /// nil follows the reply (open while waiting); a tap pins it open or shut.
    @State private var pinnedOpen: Bool?
    @State private var expandedSteps: [String: Bool] = [:]

    private var isWaiting: Bool { steps.contains { $0.kind == .search && $0.isRunning } }
    private var isOpen: Bool { pinnedOpen ?? isWaiting }
    private var runningStep: AIscendChatStep? { steps.last(where: \.isRunning) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                AIscendHaptics.selection()
                withAnimation(.snappy(duration: 0.25)) { pinnedOpen = !isOpen }
            } label: {
                HStack(spacing: 8) {
                    statusIcon(running: runningStep != nil)
                    summary
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(runningStep != nil ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                        .contentTransition(.opacity)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOpen ? "Hide Cendi's steps" : "Show Cendi's steps")

            if isOpen {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(steps) { step in
                        stepRow(step)
                    }
                }
                .padding(.leading, 4)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendChatPalette.assistantBubble.opacity(isOpen ? 0.7 : 0.35))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.12), lineWidth: 1)
        )
        .frame(maxWidth: 300, alignment: .leading)
        .animation(.snappy(duration: 0.25), value: steps)
    }

    @ViewBuilder
    private var summary: some View {
        if let runningStep {
            Text("\(runningStep.title)…")
        } else {
            Text("Reply activity · \(Int(totalSeconds.rounded()))s · \(steps.count) steps")
        }
    }

    private var totalSeconds: Double {
        guard let start = steps.first?.startedAt, let end = steps.compactMap(\.finishedAt).max() else { return 0 }
        return max(0, end.timeIntervalSince(start))
    }

    private func stepRow(_ step: AIscendChatStep) -> some View {
        let showsDetail = expandedSteps[step.id] ?? step.isRunning
        return Button {
            AIscendHaptics.selection()
            withAnimation(.snappy(duration: 0.22)) {
                expandedSteps[step.id] = !showsDetail
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                statusIcon(running: step.isRunning)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(step.title)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(step.isRunning ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                        Image(systemName: showsDetail ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    if showsDetail {
                        Text(step.detail)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func statusIcon(running: Bool) -> some View {
        if running {
            SwiftUI.ProgressView()
                .controlSize(.mini)
                .tint(AIscendTheme.Colors.accentGlow)
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 14, height: 14)
        }
    }
}

struct AIscendChatBootOverlay: View {
    var body: some View {
        ZStack {
            AIscendTheme.Colors.appBackground.opacity(0.9)
                .ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                CendiView(size: 96, role: .chat, isInteractive: false, activity: .waiting)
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
                CendiView(mood: .happy, size: 112, wavesOnAppear: true, role: .chat)

                Text("Hey, I'm Cendi")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("Your mentor on the line. Ask me anything about your skin, face, hair or routine.")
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
