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
