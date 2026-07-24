//
//  ProtocolStackPreferenceStore.swift
//  AIscend
//

import Foundation

@MainActor
final class ProtocolStackPreferenceStore: ObservableObject {
    @Published private(set) var followedStackIDs: Set<String> = []

    private let defaults: UserDefaults
    private var userId: String

    init(userId: String, defaults: UserDefaults = .standard) {
        self.userId = userId
        self.defaults = defaults
        reload()
    }

    var followedStacks: [ProtocolStackTemplate] {
        ProtocolStackTemplate.all.filter { followedStackIDs.contains($0.id) }
    }

    func applyUserID(_ userId: String) {
        guard self.userId != userId else { return }
        self.userId = userId
        reload()
    }

    func isFollowing(_ template: ProtocolStackTemplate) -> Bool {
        followedStackIDs.contains(template.id)
    }

    func toggle(_ template: ProtocolStackTemplate) {
        if followedStackIDs.contains(template.id) {
            followedStackIDs.remove(template.id)
        } else {
            followedStackIDs.insert(template.id)
        }
        persist()
    }

    private func reload() {
        followedStackIDs = Set(defaults.stringArray(forKey: key) ?? [])
    }

    private func persist() {
        defaults.set(Array(followedStackIDs).sorted(), forKey: key)
    }

    private var key: String {
        "aiscend.protocolTracker.followedStacks.\(userId)"
    }
}
