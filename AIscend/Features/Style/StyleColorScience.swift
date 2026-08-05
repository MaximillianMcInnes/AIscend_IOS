//
//  StyleColorScience.swift
//  AIscend
//

import Foundation

struct StyleLabColor: Equatable, Sendable {
    let lightness: Double
    let a: Double
    let b: Double

    var chroma: Double {
        hypot(a, b)
    }

    var hue: Double {
        let degrees = atan2(b, a) * 180 / .pi
        return degrees >= 0 ? degrees : degrees + 360
    }

    func distance(to other: StyleLabColor) -> Double {
        sqrt(
            pow(lightness - other.lightness, 2)
                + pow(a - other.a, 2)
                + pow(b - other.b, 2)
        )
    }
}

enum StyleRGBValidation: Equatable, Sendable {
    case valid(StyleLabColor)
    case malformed
}

enum StyleColorScience {
    static func validateAndConvert(_ components: [Double]) -> StyleRGBValidation {
        guard components.count == 3,
              components.allSatisfy({ $0.isFinite && (0 ... 255).contains($0) })
        else {
            return .malformed
        }
        return .valid(lab(red: components[0], green: components[1], blue: components[2]))
    }

    static func lightness(ofHex hex: String) -> Double? {
        lab(fromHex: hex)?.lightness
    }

    static func lab(fromHex hex: String) -> StyleLabColor? {
        let value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard value.count == 6, let integer = UInt64(value, radix: 16) else { return nil }
        let red = Double((integer >> 16) & 0xFF)
        let green = Double((integer >> 8) & 0xFF)
        let blue = Double(integer & 0xFF)
        return lab(red: red, green: green, blue: blue)
    }

    static func normalizedHex(_ hex: String) -> String? {
        let value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .uppercased()
        guard value.count == 6, UInt64(value, radix: 16) != nil else { return nil }
        return "#\(value)"
    }

    private static func lab(red: Double, green: Double, blue: Double) -> StyleLabColor {
        let linear = [red, green, blue].map { component -> Double in
            let srgb = component / 255
            return srgb <= 0.04045
                ? srgb / 12.92
                : pow((srgb + 0.055) / 1.055, 2.4)
        }

        // D65 reference white, 2-degree standard observer.
        let x = (linear[0] * 0.4124564 + linear[1] * 0.3575761 + linear[2] * 0.1804375) / 0.95047
        let y = (linear[0] * 0.2126729 + linear[1] * 0.7151522 + linear[2] * 0.0721750)
        let z = (linear[0] * 0.0193339 + linear[1] * 0.1191920 + linear[2] * 0.9503041) / 1.08883

        let transform: (Double) -> Double = { value in
            let epsilon = 216.0 / 24_389.0
            let kappa = 24_389.0 / 27.0
            return value > epsilon
                ? pow(value, 1.0 / 3.0)
                : (kappa * value + 16) / 116
        }

        let fx = transform(x)
        let fy = transform(y)
        let fz = transform(z)
        return StyleLabColor(
            lightness: 116 * fy - 16,
            a: 500 * (fx - fy),
            b: 200 * (fy - fz)
        )
    }
}
