//
//  AIscendHaptics.swift
//  AIscend
//

import UIKit


enum AIscendHaptics {
    // Each haptic carries its matching AIscend sound so audio feedback stays
    // consistent across the app without touching every call site.

    static func lightTap() {
        impact(.light, intensity: 0.55)
        AIscendSound.tap.play()
    }

    static func softImpact() {
        impact(.soft, intensity: 0.75)
        AIscendSound.tap.play()
    }

    static func mediumImpact() {
        impact(.medium, intensity: 0.82)
        AIscendSound.advance.play()
    }

    static func selection() {
        perform {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        AIscendSound.select.play()
    }

    static func success() {
        notification(.success)
        AIscendSound.success.play()
    }

    /// The success buzz alone, for moments that play their own sound.
    static func successHapticOnly() {
        notification(.success)
    }

    /// The selection tick alone, for steps that should stay quiet.
    static func selectionHapticOnly() {
        perform {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    static func warning() {
        notification(.warning)
        AIscendSound.blocked.play()
    }

    static func error() {
        ReviewMomentsPolicy.standard.noteError()
        notification(.error)
        AIscendSound.blocked.play()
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
    case routineCompletion
    case undo
    case apply
    case selection
    case streak

    /// Routine cues use the shared AIscend palette instead of system clicks.
    func play(enabled: Bool) {
        guard enabled else {
            return
        }

        switch self {
        case .completion:
            AIscendSound.success.play()
        case .routineCompletion:
            AIscendSound.milestone.play()
        case .undo:
            AIscendSound.undo.play()
        case .apply:
            AIscendSound.advance.play()
        case .selection:
            AIscendSound.select.play()
        case .streak:
            AIscendSound.streak.play()
        }
    }
}
