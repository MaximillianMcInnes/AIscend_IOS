//
//  AIscendChatReviewRewardStore.swift
//  AIscend
//

import Foundation

struct AIscendChatReviewRewardStore {
    static let bonusChatCount = 3

    private enum Keys {
        static let didClaimReviewBonus = "aiscend.chat.reviewBonus.claimed"
        static let didConfirmFiveStarRating = "aiscend.chat.reviewBonus.confirmedFiveStar"
        static let remainingReviewBonusChats = "aiscend.chat.reviewBonus.remaining"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        clearUnconfirmedLegacyBonusIfNeeded()
    }

    var didClaimReviewBonus: Bool {
        defaults.bool(forKey: Keys.didClaimReviewBonus) && defaults.bool(forKey: Keys.didConfirmFiveStarRating)
    }

    var remainingBonusChats: Int {
        guard didClaimReviewBonus else {
            return 0
        }

        return max(defaults.integer(forKey: Keys.remainingReviewBonusChats), 0)
    }

    func claimBonusAfterVerifiedFiveStarReviewIfNeeded() -> Int {
        guard !didClaimReviewBonus else {
            return remainingBonusChats
        }

        defaults.set(true, forKey: Keys.didConfirmFiveStarRating)
        defaults.set(true, forKey: Keys.didClaimReviewBonus)
        defaults.set(Self.bonusChatCount, forKey: Keys.remainingReviewBonusChats)
        return Self.bonusChatCount
    }

    func consumeBonusChatIfAvailable() -> Bool {
        let remaining = remainingBonusChats
        guard remaining > 0 else {
            return false
        }

        defaults.set(remaining - 1, forKey: Keys.remainingReviewBonusChats)
        return true
    }

    private func clearUnconfirmedLegacyBonusIfNeeded() {
        guard defaults.bool(forKey: Keys.didClaimReviewBonus),
              !defaults.bool(forKey: Keys.didConfirmFiveStarRating)
        else {
            return
        }

        defaults.set(false, forKey: Keys.didClaimReviewBonus)
        defaults.set(0, forKey: Keys.remainingReviewBonusChats)
    }
}
