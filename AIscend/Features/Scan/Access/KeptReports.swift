//
//  KeptReports.swift
//  AIscend
//

import Foundation

/// Scan reports opened while subscribed stay unlocked after cancelling ("what you unlock is yours to keep").
/// The backend marks every scan premium, so the record of which reports were paid for lives here.
/// shortcut: device-only UserDefaults; add the key to the account backup (localBackups) when reinstall restore matters.
enum KeptReports {
    static let key = "aiscend.keptReportScanIDs.v1"

    static func contains(_ scanID: String?, defaults: UserDefaults = .standard) -> Bool {
        guard let scanID, !scanID.isEmpty else { return false }
        return (defaults.stringArray(forKey: key) ?? []).contains(scanID)
    }

    static func keep(_ scanID: String?, defaults: UserDefaults = .standard) {
        guard let scanID, !scanID.isEmpty, !contains(scanID, defaults: defaults) else { return }
        defaults.set((defaults.stringArray(forKey: key) ?? []) + [scanID], forKey: key)
    }
}
