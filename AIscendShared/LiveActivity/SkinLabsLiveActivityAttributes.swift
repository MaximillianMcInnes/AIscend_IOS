//
//  SkinLabsLiveActivityAttributes.swift
//  AIscendShared
//
//  Live Activity model for an in-flight Skin Labs analysis. Compiled into both
//  the app (which starts/updates/ends the activity) and the widget extension
//  (which renders it on the Lock Screen and in the Dynamic Island).
//
//  The step schedule lives here so the widget can animate the progress track
//  from timestamps alone: iOS suspends the app ~30s after it is backgrounded,
//  but timer-driven progress views keep moving without any updates.
//

import ActivityKit
import Foundation

struct SkinLabsLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Status: String, Codable, Hashable {
            case running
            case ready
            case failed
        }

        var status: Status
        /// Index into `SkinLabsLiveActivityAttributes.steps`.
        var stepIndex: Int
    }

    /// When the server accepted the analysis; the step schedule starts here.
    var startedAt: Date

    struct Step: Hashable {
        let short: String
        let title: String
        /// Seconds this step is shown before the next one starts.
        let duration: TimeInterval
    }

    /// Seven presentation steps, roughly evenly paced across the ~4 minute ETA.
    static let steps: [Step] = [
        Step(short: "Upload", title: "Photo secured", duration: 29),
        Step(short: "Map", title: "Mapping facial regions", duration: 35),
        Step(short: "Texture", title: "Analysing skin texture", duration: 32),
        Step(short: "Pores", title: "Detecting pores & blemishes", duration: 36),
        Step(short: "Tone", title: "Measuring tone & redness", duration: 33),
        Step(short: "Hydration", title: "Estimating hydration & oil", duration: 37),
        Step(short: "Report", title: "Building your skin report", duration: 38)
    ]

    static var expectedDuration: TimeInterval { steps.reduce(0) { $0 + $1.duration } }

    var expectedEnd: Date { startedAt.addingTimeInterval(Self.expectedDuration) }

    /// Start/end of a step on the schedule that began at `startedAt`.
    func interval(forStep index: Int) -> ClosedRange<Date> {
        let clamped = min(max(index, 0), Self.steps.count - 1)
        let offset = Self.steps.prefix(clamped).reduce(0) { $0 + $1.duration }
        let start = startedAt.addingTimeInterval(offset)
        return start...start.addingTimeInterval(Self.steps[clamped].duration)
    }

    /// The step the schedule says should be showing at `date`.
    static func stepIndex(at date: Date, startedAt: Date) -> Int {
        var elapsed = date.timeIntervalSince(startedAt)
        for (index, step) in steps.enumerated() {
            if elapsed < step.duration { return index }
            elapsed -= step.duration
        }
        return steps.count - 1
    }
}

extension SkinLabsLiveActivityAttributes.ContentState {
    var clampedStep: Int {
        min(max(stepIndex, 0), SkinLabsLiveActivityAttributes.steps.count - 1)
    }

    var stepNumber: Int { clampedStep + 1 }

    var step: SkinLabsLiveActivityAttributes.Step {
        SkinLabsLiveActivityAttributes.steps[clampedStep]
    }

    /// Overall 0...1 progress, for rings and compact views.
    var fraction: Double {
        status == .ready ? 1 : Double(clampedStep + 1) / Double(SkinLabsLiveActivityAttributes.steps.count + 1)
    }
}
