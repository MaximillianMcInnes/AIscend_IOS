//
//  MogBattleLiveActivityController.swift
//  AIscend
//
//  Drives the Mog Battle Live Activity (Lock Screen + Dynamic Island) so people
//  can leave the app while the matchup is scored, and posts a "verdict is in"
//  notification when it finishes in the background. The widget extension
//  renders it from `MogBattleLiveActivityAttributes`.
//

import ActivityKit
import Foundation
import UIKit
import UserNotifications

@MainActor
final class MogBattleLiveActivityController {
    static let shared = MogBattleLiveActivityController()

    private typealias Attributes = MogBattleLiveActivityAttributes
    private typealias State = Attributes.ContentState

    /// Scoring can take a couple of minutes and iOS suspends the app ~30s after
    /// it's backgrounded. Past this the Lock Screen asks the person to open
    /// AIscend instead of showing a frozen stage as live.
    nonisolated private static let staleInterval: TimeInterval = 4 * 60
    private static let finishedDismissDelay: TimeInterval = 15 * 60
    private static let notificationID = "aiscend.notifications.mogBattle.finished"

    private var activity: Activity<Attributes>?
    private var stageIndex = 0

    func start() {
        // Activities left behind by a previous launch (killed mid-battle).
        endActivities(Activity<Attributes>.activities)
        stageIndex = 0
        activity = nil

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: Attributes(startedAt: .now),
            content: content(status: .running, stage: 0),
            pushType: nil
        )
    }

    func update(for stage: MogBattleRunStage) {
        let index: Int
        switch stage {
        case .preparing: index = 0
        case .uploading: index = 1
        case .comparing: index = 2
        case .revealing: index = 3
        }
        guard let activity, index > stageIndex else { return }
        stageIndex = index
        let next = content(status: .running, stage: index)
        Task { await activity.update(next) }
    }

    /// Shows the final state. In the foreground the activity is removed at
    /// once; otherwise it stays on the Lock Screen until the person comes back
    /// and a notification tells them the result is ready.
    func finish(succeeded: Bool) {
        let isInForeground = UIApplication.shared.applicationState == .active
        if !isInForeground {
            postFinishedNotification(succeeded: succeeded)
        }

        guard let activity else { return }
        self.activity = nil

        let final = content(
            status: succeeded ? .ready : .failed,
            stage: succeeded ? Attributes.stations.count - 1 : stageIndex,
            staleDate: nil
        )

        guard !isInForeground else {
            Task { await activity.end(final, dismissalPolicy: .immediate) }
            return
        }

        Task {
            await activity.end(
                final,
                dismissalPolicy: .after(.now.addingTimeInterval(Self.finishedDismissDelay))
            )
        }
    }

    func cancel() {
        guard let activity else { return }
        self.activity = nil
        endActivities([activity])
    }

    /// Clears finished activities once the person is back in the app.
    func clearFinishedActivities() {
        guard activity == nil else { return }
        endActivities(Activity<Attributes>.activities)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }

    private func postFinishedNotification(succeeded: Bool) {
        let content = UNMutableNotificationContent()
        content.title = succeeded ? "The verdict is in ⚡️" : "Your Mog Battle needs attention"
        content.body = succeeded
            ? "Your Mog Battle is scored. Tap to see who won."
            : "The battle couldn't finish. Tap to retry. Your photos are saved."
        content.sound = .default
        content.userInfo = ["deep_link": "aiscend://mog-battle"]

        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    private func content(
        status: State.Status,
        stage: Int,
        staleDate: Date? = .now.addingTimeInterval(MogBattleLiveActivityController.staleInterval)
    ) -> ActivityContent<State> {
        ActivityContent(state: State(status: status, stageIndex: stage), staleDate: staleDate)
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
