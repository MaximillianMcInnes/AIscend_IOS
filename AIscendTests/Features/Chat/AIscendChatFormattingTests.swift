//
//  AIscendChatFormattingTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct AIscendChatFormattingTests {

    @Test func cleanerDropsSourcesSectionAndCitations() {
        let raw = """
        Use a gentle cleanser [1] and SPF daily【4:0†source】.

        Sources:
        - https://example.com/skin
        - Some journal
        """

        #expect(AIscendChatAnswerCleaner.clean(raw) == "Use a gentle cleanser and SPF daily.")
    }

    @Test func cleanerKeepsLinkTextAndRestoresEscapedNewlines() {
        let raw = "First paragraph with [a guide](https://example.com/guide).\\n\\nSecond paragraph."

        #expect(AIscendChatAnswerCleaner.clean(raw) == "First paragraph with a guide.\n\nSecond paragraph.")
    }

    @Test func blockParserSeparatesHeadingsListsAndParagraphs() {
        let blocks = AIscendChatBlock.parse("""
        ## Morning
        Start simple.

        - Cleanser
        - SPF
        1. Drink water
        2) Stretch
        **Evening**
        """)

        #expect(blocks == [
            .heading(level: 2, "Morning"),
            .paragraph("Start simple."),
            .bullet("Cleanser"),
            .bullet("SPF"),
            .numbered(1, "Drink water"),
            .numbered(2, "Stretch"),
            .heading(level: 3, "Evening")
        ])
    }
}

struct AIscendChatHistoryAndFollowUpTests {

    private func thread(title: String, _ messages: [AIscendChatMessage]) -> AIscendChatThread {
        AIscendChatThread(id: "t1", email: "a@b.c", title: title, messages: messages, updatedAt: .now, createdAt: .now)
    }

    @Test func historyRowShowsPlainSnippetAndQuestionTitle() {
        let row = thread(title: AIscendChatTitleBuilder.untitledFallback, [
            .user("Build me a simple skincare routine"),
            .bot("### Morning\n- **Gentle cleanser** [1]\n- SPF 30 https://x.com")
        ])
        #expect(row.historyTitle == "Build me a simple skincare routine")
        #expect(row.historySnippet == "Morning Gentle cleanser SPF 30")
    }

    @Test func unansweredQuestionPreviewsAsYou() {
        #expect(thread(title: "Sleep", [.user("How do I sleep better?")]).historySnippet == "You: How do I sleep better?")
    }

    @Test func followUpsFitTheAnswerAndStopAtThree() {
        let picks = AIscendChatFollowUps.suggestions(question: "skincare for acne", answer: "Use a cleanser and SPF every morning.")
        #expect(picks.count == 3)
        #expect(picks.first == "Which products fit a small budget?")
        #expect(Set(picks).count == picks.count)
        #expect(AIscendChatFollowUps.suggestions(question: "hi", answer: "Hello!") == ["What should I do first?", "Explain it simpler"])
    }
}
