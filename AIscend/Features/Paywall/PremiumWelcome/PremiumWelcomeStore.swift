//
//  PremiumWelcomeStore.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

/// Per-user state for the post-purchase premium checklist shown on Home.
@MainActor
final class PremiumWelcomeStore: ObservableObject {
    static let shared = PremiumWelcomeStore()

    @Published private(set) var isActive = false
    @Published private(set) var isDismissed = false
    @Published private(set) var completedPillars: Set<PremiumPillar> = []

    private let defaults: UserDefaults
    private var loadedUserID: String?

    private static let activeKeyPrefix = "aiscend.premiumWelcome.active.v1."
    private static let dismissedKeyPrefix = "aiscend.premiumWelcome.dismissed.v1."
    private static let completedKeyPrefix = "aiscend.premiumWelcome.completed.v1."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    var isChecklistVisible: Bool {
        isActive && !isDismissed && completedPillars.count < PremiumPillar.allCases.count
    }

    /// Call once after a verified new purchase.
    func activate() {
        reload()
        guard let userID = loadedUserID else { return }
        defaults.set(true, forKey: Self.activeKeyPrefix + userID)
        defaults.set(false, forKey: Self.dismissedKeyPrefix + userID)
        isActive = true
        isDismissed = false
    }

    func markCompleted(_ pillar: PremiumPillar) {
        reload()
        guard isActive, let userID = loadedUserID, !completedPillars.contains(pillar) else { return }
        completedPillars.insert(pillar)
        defaults.set(completedPillars.map(\.rawValue), forKey: Self.completedKeyPrefix + userID)
        AIScendPaywallAnalytics.track("premium_checklist_completed_item", params: ["pillar": pillar.rawValue])
    }

    func dismiss() {
        guard let userID = loadedUserID else { return }
        defaults.set(true, forKey: Self.dismissedKeyPrefix + userID)
        isDismissed = true
        AIScendPaywallAnalytics.track(
            "premium_checklist_dismissed",
            params: ["completed_count": "\(completedPillars.count)"]
        )
    }

    /// Re-reads persisted state when the signed-in user changes.
    func reload() {
        let userID = Self.currentUserID()
        guard userID != loadedUserID else { return }
        loadedUserID = userID

        guard let userID else {
            isActive = false
            isDismissed = false
            completedPillars = []
            return
        }

        isActive = defaults.bool(forKey: Self.activeKeyPrefix + userID)
        isDismissed = defaults.bool(forKey: Self.dismissedKeyPrefix + userID)
        let raw = defaults.stringArray(forKey: Self.completedKeyPrefix + userID) ?? []
        completedPillars = Set(raw.compactMap(PremiumPillar.init(rawValue:)))
    }

    private static func currentUserID() -> String? {
        #if canImport(FirebaseAuth)
        let uid = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines)
        return uid?.isEmpty == false ? uid : nil
        #else
        return nil
        #endif
    }
}
