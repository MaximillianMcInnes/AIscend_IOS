//
//  RoutineFeedbackService.swift
//  AIscend
//

import Foundation

struct RoutineFeedbackPreferences: Sendable {
    let soundEnabled: Bool
    let hapticsEnabled: Bool

    static func standard(soundEnabled: Bool) -> RoutineFeedbackPreferences {
        RoutineFeedbackPreferences(soundEnabled: soundEnabled, hapticsEnabled: true)
    }
}

@MainActor
enum RoutineFeedbackService {
    static func taskComplete(preferences: RoutineFeedbackPreferences) {
        if preferences.hapticsEnabled { AIscendHaptics.lightTap() }
        AIscendRoutineFeedbackSound.completion.play(enabled: preferences.soundEnabled)
    }

    static func routineComplete(preferences: RoutineFeedbackPreferences) {
        if preferences.hapticsEnabled { AIscendHaptics.success() }
        AIscendRoutineFeedbackSound.routineCompletion.play(enabled: preferences.soundEnabled)
    }

    static func streakMilestone(preferences: RoutineFeedbackPreferences) {
        if preferences.hapticsEnabled { AIscendHaptics.mediumImpact() }
        AIscendRoutineFeedbackSound.streak.play(enabled: preferences.soundEnabled)
    }

    static func progressImproved(preferences: RoutineFeedbackPreferences) {
        if preferences.hapticsEnabled { AIscendHaptics.softImpact() }
        AIscendRoutineFeedbackSound.selection.play(enabled: preferences.soundEnabled)
    }
}
