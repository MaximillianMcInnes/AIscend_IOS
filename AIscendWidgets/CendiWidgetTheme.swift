//
//  CendiWidgetTheme.swift
//  AIscendWidgets
//
//  AIscendMascot (AIscendShared/Cendi) draws with a few app theme colours and
//  reads the app's scrolling environment key. Neither exists in the extension,
//  so this file supplies the same values for the widget target only.
//

import SwiftUI

enum AIscendTheme {
    enum Colors {
        // Same values as AIscend/Core/Design/AIscendTheme.swift.
        static let accentPrimary = Color(red: 0x7C / 255, green: 0x3A / 255, blue: 0xED / 255)
        static let accentDeep = Color(red: 0x4D / 255, green: 0x2A / 255, blue: 0x92 / 255)
        static let accentGlow = Color(red: 0xB5 / 255, green: 0x96 / 255, blue: 0xFF / 255)
        static let accentMint = Color(red: 0x73 / 255, green: 0xE0 / 255, blue: 0xD0 / 255)
        static let textPrimary = Color(red: 0xF7 / 255, green: 0xF4 / 255, blue: 0xFF / 255)
    }
}

extension EnvironmentValues {
    /// Widgets never scroll; the mascot only reads this to pause its idle loop.
    var aiscendIsScrolling: Bool { false }
}
