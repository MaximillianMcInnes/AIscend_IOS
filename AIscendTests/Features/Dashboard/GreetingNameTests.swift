//
//  GreetingNameTests.swift
//  AIscendTests
//

import Testing
@testable import AIscend

struct GreetingNameTests {
    @Test(arguments: [
        "7579kzj2xx@privaterelay.appleid.com",
        "7579kzj2xx",
        "max@example.com",
        "Climber",
        "user_123",
        "xqzvkt",
        "A",
        "   "
    ])
    func rejectsGeneratedNames(_ raw: String) {
        #expect(GreetingName.firstName(from: raw) == nil)
    }

    @Test func keepsRealFirstNames() {
        #expect(GreetingName.firstName(from: "max McInnes") == "Max")
        #expect(GreetingName.firstName(from: "Zoë") == "Zoë")
        #expect(GreetingName.firstName(from: "Jean-Luc") == "Jean-Luc")
        #expect(GreetingName.firstName(from: "Lyn") == "Lyn")
    }

    @Test func onboardingNameWinsThenAuthThenNone() {
        #expect(GreetingName.resolve("Max", "Maximillian McInnes") == "Max")
        #expect(GreetingName.resolve("", "Sam Lee") == "Sam")
        #expect(GreetingName.resolve(nil, "7579kzj2xx@privaterelay.appleid.com") == nil)
    }
}
