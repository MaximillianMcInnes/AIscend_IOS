//
//  ScanLiveActivityController.swift
//  AIscend
//
//  Drives the scan Live Activity (Lock Screen + Dynamic Island) so people can
//  leave the app while the analysis runs. The widget extension renders it from
//  `ScanLiveActivityAttributes`.
//

import ActivityKit
import Foundation
import UIKit

@MainActor
final class ScanLiveActivityController {
    static let shared = ScanLiveActivityController()

    private typealias State = ScanLiveActivityAttributes.ContentState

    /// iOS can suspend the app ~30s after it is backgrounded, after which the
    /// activity can't advance on its own. Past this, the Lock Screen asks the
    /// person to open AIscend instead of showing a frozen stage as live.
    nonisolated private static let staleInterval: TimeInterval = 90
    private static let finishedDismissDelay: TimeInterval = 15 * 60

    private var activity: Activity<ScanLiveActivityAttributes>?
    private var stageTask: Task<Void, Never>?
    private var stageIndex = 0

    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start() {
        // Activities left behind by a previous launch (killed mid-scan).
        endActivities(Activity<ScanLiveActivityAttributes>.activities)
        stageTask?.cancel()
        stageIndex = 0
        activity = nil

        guard areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: ScanLiveActivityAttributes(startedAt: .now),
            content: content(status: .running, stage: 0),
            pushType: nil
        )
    }

    /// Mirrors the stage pacing of the in-app loading screen.
    func update(for phase: ScanAnalysisRequestPhase) {
        guard activity != nil else { return }

        switch phase {
        case .preparing, .uploading:
            setStage(0)
        case .analysing:
            setStage(1)
            stageTask?.cancel()
            stageTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_700_000_000)
                guard !Task.isCancelled else { return }
                self?.setStage(2)
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                guard !Task.isCancelled else { return }
                self?.setStage(3)
            }
        case .complete:
            setStage(ScanLiveActivityAttributes.stageNames.count - 1)
        case .idle, .error:
            break
        }
    }

    /// Shows the final state. If the app is in front the activity is removed
    /// immediately; otherwise it stays on the Lock Screen until the person
    /// comes back. `alertUser` lights up the island/Lock Screen, for people
    /// who won't get the "scan ready" notification.
    func finish(succeeded: Bool, alertUser: Bool) {
        stageTask?.cancel()
        stageTask = nil
        guard let activity else { return }
        self.activity = nil

        let final = content(
            status: succeeded ? .ready : .failed,
            stage: succeeded ? ScanLiveActivityAttributes.stageNames.count - 1 : stageIndex,
            staleDate: nil
        )

        guard UIApplication.shared.applicationState != .active else {
            Task { await activity.end(final, dismissalPolicy: .immediate) }
            return
        }

        Task {
            if alertUser {
                let alert = AlertConfiguration(
                    title: succeeded ? "Your scan is ready" : "Your scan needs attention",
                    body: succeeded ? "Tap to see your results." : "Tap to retry. Your photos are saved.",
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
        stageTask?.cancel()
        stageTask = nil
        guard let activity else { return }
        self.activity = nil
        endActivities([activity])
    }

    /// Clears finished activities once the person is back in the app.
    func clearFinishedActivities() {
        guard activity == nil else { return }
        endActivities(Activity<ScanLiveActivityAttributes>.activities)
    }

    private func setStage(_ index: Int) {
        guard let activity, index > stageIndex else { return }
        stageIndex = index
        let next = content(status: .running, stage: index)
        Task { await activity.update(next) }
    }

    private func content(
        status: State.Status,
        stage: Int,
        staleDate: Date? = .now.addingTimeInterval(ScanLiveActivityController.staleInterval)
    ) -> ActivityContent<State> {
        let steps = ScanAnalysisStep.journeySteps
        let headline = status == .ready
            ? "Your results are ready"
            : steps[min(max(stage, 0), steps.count - 1)].title
        return ActivityContent(
            state: State(status: status, stageIndex: stage, headline: headline),
            staleDate: staleDate
        )
    }

    private func endActivities(_ activities: [Activity<ScanLiveActivityAttributes>]) {
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
