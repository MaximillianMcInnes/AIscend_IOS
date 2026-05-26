//
//  AIscendHaptics.swift
//  AIscend
//

import UIKit

#if canImport(AudioToolbox)
import AudioToolbox
#endif

enum AIscendHaptics {
    static func lightTap() {
        impact(.light, intensity: 0.55)
    }

    static func softImpact() {
        impact(.soft, intensity: 0.75)
    }

    static func mediumImpact() {
        impact(.medium, intensity: 0.82)
    }

    static func selection() {
        perform {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    static func success() {
        notification(.success)
    }

    static func warning() {
        notification(.warning)
    }

    static func error() {
        notification(.error)
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat? = nil) {
        perform {
            let generator = UIImpactFeedbackGenerator(style: style)
            generator.prepare()
            if let intensity {
                generator.impactOccurred(intensity: intensity)
            } else {
                generator.impactOccurred()
            }
        }
    }

    private static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        perform {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(type)
        }
    }

    private static func perform(_ feedback: () -> Void) {
        #if os(iOS) && !targetEnvironment(simulator)
        feedback()
        #else
        _ = feedback
        #endif
    }
}

enum AIscendRoutineFeedbackSound {
    case completion
    case undo
    case apply
    case selection

    func play(enabled: Bool) {
        guard enabled else {
            return
        }

        #if canImport(AudioToolbox)
        AudioServicesPlaySystemSound(soundID)
        #endif
    }

    #if canImport(AudioToolbox)
    private var soundID: SystemSoundID {
        switch self {
        case .completion:
            1104
        case .undo:
            1156
        case .apply:
            1113
        case .selection:
            1105
        }
    }
    #endif
}
