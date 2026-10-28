//
//  AIscendShareLinks.swift
//  AIscend
//
//  One place for the download link and invite copy every share surface appends,
//  so a shared card or caption always tells the viewer how to get the app.
//

import Foundation
import UIKit

enum AIscendShareLinks {
    static let appStoreURL = URL(string: "https://apps.apple.com/app/id6761954851")!

    private static let referralCodeKey = "aiscend.referrals.ownCode"

    /// The signed-in user's own referral code, cached when the referral dashboard loads it.
    static var cachedReferralCode: String? {
        get {
            let code = UserDefaults.standard.string(forKey: referralCodeKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return code?.isEmpty == false ? code : nil
        }
        set {
            UserDefaults.standard.set(newValue, forKey: referralCodeKey)
        }
    }

    /// Appended to every shared caption.
    static var captionFooter: String {
        var lines = ["Get your score on AIscend 👇", appStoreURL.absoluteString]
        if let code = cachedReferralCode {
            lines.append("Use my code \(code) when you join.")
        }
        return lines.joined(separator: "\n")
    }

    static func caption(_ text: String) -> String {
        "\(text)\n\n\(captionFooter)"
    }

    /// The plain "come try AIscend" invite used by the share-the-app entry points.
    static var inviteText: String {
        caption("I’ve been using AIscend to scan my face and build a glow-up routine. Try it and see your score.")
    }

    /// Presents the system share sheet from the top-most view controller.
    @MainActor
    static func presentShareSheet(items: [Any]) {
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = top.view
        top.present(controller, animated: true)
        AnalyticsManager.logRaw("app_share_opened", parameters: [:])
    }
}
