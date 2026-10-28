//
//  AIscendAppGroup.swift
//  AIscendShared
//
//  Compiled into both the app and the AIscendWidgets extension (the AIscendShared
//  folder is a synchronized group in both targets).
//

import Foundation

enum AIscendAppGroup {
    static let identifier = "group.uk.co.aiscend.AIscend"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}
