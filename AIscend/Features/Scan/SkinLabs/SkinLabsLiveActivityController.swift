//
//  SkinLabsLiveActivityController.swift
//  AIscend
//
//  Drives the Skin Labs Live Activity (Lock Screen + Dynamic Island) so people
//  can leave the app while the server analysis runs. The widget extension
//  renders it from `SkinLabsLiveActivityAttributes`; its progress track and
//  ETA countdown are timer-driven, so they keep moving while iOS has the app
//  suspended.
//

import ActivityKit
import Foundation
import UIKit

@MainActor
final class SkinLabsLiveActivityController {
    static let shared = SkinLabsLiveActivityController()

    private typealias Attributes = SkinLabsLiveActivityAttributes
    private typealias State = Attributes.ContentState

    /// Past the ETA plus this grace period the Lock Screen asks the person to
    /// open AIscend instead of showing a frozen step as live.
    private static let staleGrace: TimeInterval = 90
    private static let finishedDismissDelay: TimeInterval = 15 * 60

    private var activity: Activity<Attributes>?
    private var stepIndex = 0

    /// Start of the running activity, including one left by a previous launch,
    /// so a resumed analysis keeps its original ETA.
    var runningStartDate: Date? {
        activity?.attributes.startedAt
            ?? Activity<Attributes>.activities.first { $0.activityState == .active }?.attributes.startedAt
    }

    /// Starts (or adopts) the activity for an analysis accepted at `startedAt`.
    func start(startedAt: Date) {
        if let activity, activity.activityState == .active {
            return
        }
        // Adopt an activity left by a previous launch rather than stacking a second one.
        let existing = Activity<Attributes>.activities.filter { $0.activityState == .active }
        if let adopted = existing.first {
            activity = adopted
            stepIndex = adopted.content.state.stepIndex
            endActivities(Array(existing.dropFirst()))
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = Attributes(startedAt: startedAt)
        stepIndex = Attributes.stepIndex(at: .now, startedAt: startedAt)
        activity = try? Activity.request(
            attributes: attributes,
            content: content(status: .running, step: stepIndex, attributes: attributes),
            pushType: nil
        )
    }

    func setStep(_ index: Int) {
        guard let activity, index > stepIndex else { return }
        stepIndex = min(index, Attributes.steps.count - 1)
        let next = content(status: .running, step: stepIndex, attributes: activity.attributes)
        Task { await activity.update(next) }
    }

    /// Shows the final state. If the app is in front the activity is removed
    /// immediately; otherwise it stays on the Lock Screen until the person
    /// comes back. `alertUser` lights up the island/Lock Screen for people who
    /// won't get the "report ready" notification.
    func finish(succeeded: Bool, alertUser: Bool) {
        guard let activity else { return }
        self.activity = nil

        let final = ActivityContent(
            state: State(status: succeeded ? .ready : .failed, stepIndex: succeeded ? Attributes.steps.count - 1 : stepIndex),
            staleDate: nil
        )

        guard UIApplication.shared.applicationState != .active else {
            Task { await activity.end(final, dismissalPolicy: .immediate) }
            return
        }

        Task {
            if alertUser {
                let alert = AlertConfiguration(
                    title: succeeded ? "Your Skin Labs report is ready" : "Your skin analysis needs attention",
                    body: succeeded ? "Tap to see your skin scores." : "Tap to retry. Your photo is saved.",
                    sound: .default
                )
                await activity.update(final, alertConfiguration: alert)
            }
            await activity.end(
                final,
                dismissalPolicy: .after(.now.addingTimeInterval(Self.finishedDismissDelay))
            )
        }
    }

    func cancel() {
        guard let activity else {
            endActivities(Activity<Attributes>.activities)
            return
        }
        self.activity = nil
        endActivities([activity])
    }

    private func content(
        status: State.Status,
        step: Int,
        attributes: Attributes
    ) -> ActivityContent<State> {
        ActivityContent(
            state: State(status: status, stepIndex: step),
            staleDate: attributes.expectedEnd.addingTimeInterval(Self.staleGrace)
        )
    }

    private func endActivities(_ activities: [Activity<Attributes>]) {
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
