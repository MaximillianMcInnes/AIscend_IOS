//
//  SkinBreakoutDetectorTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SkinBreakoutDetectorTests {
    @Test func plainSkinHasNoSpots() {
        #expect(SkinBreakoutDetector.detect(in: Self.skin()).isEmpty)
    }

    @Test func findsRedSpotsAndDarkDotsWhereTheyAre() throws {
        let red = [(40, 40), (120, 50), (60, 140), (150, 150), (100, 100)]
        let dark = [(30, 170), (170, 30)]
        let spots = SkinBreakoutDetector.detect(in: Self.skin(red: red, dark: dark))

        #expect(spots.filter { !$0.isDark }.count == red.count)
        #expect(spots.filter(\.isDark).count == dark.count)
        for (x, y) in red {
            let match = try #require(spots.first { !$0.isDark && abs($0.x * 200 - Double(x)) < 2 && abs($0.y * 200 - Double(y)) < 2 })
            #expect(match.radius > 0.005 && match.radius < 0.03)
        }
    }

    /// A 200×200 skin-coloured photo with red disks (radius 4) and dark dots (radius 2).
    private static func skin(red: [(Int, Int)] = [], dark: [(Int, Int)] = []) -> RGBPixels {
        let side = 200
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                var colour: (UInt8, UInt8, UInt8) = (205, 160, 140)
                if red.contains(where: { ($0.0 - x) * ($0.0 - x) + ($0.1 - y) * ($0.1 - y) <= 16 }) { colour = (215, 95, 95) }
                if dark.contains(where: { ($0.0 - x) * ($0.0 - x) + ($0.1 - y) * ($0.1 - y) <= 4 }) { colour = (95, 70, 60) }
                let offset = (y * side + x) * 4
                (bytes[offset], bytes[offset + 1], bytes[offset + 2]) = colour
            }
        }
        return RGBPixels(width: side, height: side, bytes: bytes)
    }
}
