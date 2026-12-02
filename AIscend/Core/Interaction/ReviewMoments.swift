//
//  ReviewMoments.swift
//  AIscend
//
//  When AIscend may ask for an App Store rating: once in onboarding, then only
//  at real wins (a finished Today plan, a 3- or 7-day streak, a rescan that
//  went up, a finished Skin Labs scan). Cendi says a short "good job" line and
//  the native review sheet does the rest: no custom stars, no gating on the
//  answer, nothing asked in return (App Review 5.6.1).
//
//  After the first face scan (onboarding 3D read, or a fresh in-app report) the ask is a
//  whole Cendi page instead (`ScanReviewAskPage`): one "Rate AIscend" button that calls
//  the same system sheet and a quiet "Not now", same caps, same answer-blind rules.
//
//  Caps: one ask per moment ever, 30 days between asks, three a year, and none
//  in the session where an error showed or the one after it.
//
//  Testing: iOS never shows the sheet in TestFlight builds (requestReview is a no-op
//  there), so "no prompt in TestFlight" is expected. Debug builds always show it; the
//  App Store build shows it within Apple's own limit. Check `review_requested` events.
//

import StoreKit
import SwiftUI

enum ReviewMoment: String, CaseIterable {
    case onboarding
    /// End of onboarding, once Cendi has built the plan. Throttled like the rest,
    /// so it stays quiet if the face-mesh ask already ran.
    case planBuilt
    case firstTodayPlan
    case streak3
    case streak7
    case improvedRescan
    case skinLabsScan
    /// Right after a scan report is fully read, before the "Well done" routine-builder beat
    /// (shown as the full review page).
    case scanResultsRead

    var cendiLine: CendiLine {
        switch self {
        case .onboarding: CendiLine(text: "Good job. That's your face, mapped.", mood: .proud)
        case .planBuilt: CendiLine(text: "Done! Built from your answers, not a template.", mood: .celebrating)
        case .firstTodayPlan: CendiLine(text: "Whole plan done. That's how it starts!", mood: .celebrating)
        case .streak3: CendiLine(text: "Three days in a row. You're on a roll.", mood: .proud)
        case .streak7: CendiLine(text: "A full week straight. So proud of you!", mood: .celebrating)
        case .improvedRescan: CendiLine(text: "Your score went up. The work is showing!", mood: .celebrating)
        case .skinLabsScan: CendiLine(text: "Skin report done. Nice work showing up.", mood: .proud)
        case .scanResultsRead: CendiLine(text: "You read every result. That's rare.", mood: .proud)
        }
    }
}

/// The rules, on UserDefaults so they survive relaunches and can be unit tested.
/// Per device, like the system's own review limit.
struct ReviewMomentsPolicy {
    static let spacing: TimeInterval = 30 * 24 * 60 * 60
    static let yearlyCap = 3

    private enum Key {
        static let askDates = "aiscend.reviewMoments.askDates"
        static let askedMoments = "aiscend.reviewMoments.askedMoments"
        static let session = "aiscend.reviewMoments.session"
        static let errorSession = "aiscend.reviewMoments.errorSession"
    }

    /// The app's policy. Its first use in a launch counts a new session, so an
    /// error before the main screen (say in onboarding) still lands in this launch.
    static let standard: ReviewMomentsPolicy = {
        let policy = ReviewMomentsPolicy()
        policy.beginSession()
        return policy
    }()

    var defaults: UserDefaults = .standard

    var session: Int { defaults.integer(forKey: Key.session) }

    func beginSession() {
        defaults.set(session + 1, forKey: Key.session)
    }

    /// A user-facing error: no asks for the rest of this session or the next one.
    func noteError() {
        defaults.set(session, forKey: Key.errorSession)
    }

    func canAsk(_ moment: ReviewMoment, now: Date = .now) -> Bool {
        if defaults.stringArray(forKey: Key.askedMoments)?.contains(moment.rawValue) == true { return false }
        if let errorSession = defaults.object(forKey: Key.errorSession) as? Int, session <= errorSession + 1 { return false }
        let dates = askDates
        if let last = dates.max(), now.timeIntervalSince(last) < Self.spacing { return false }
        let yearAgo = now.addingTimeInterval(-365 * 24 * 60 * 60)
        return dates.filter { $0 > yearAgo }.count < Self.yearlyCap
    }

    func recordAsk(_ moment: ReviewMoment, now: Date = .now) {
        defaults.set(askDates.map(\.timeIntervalSince1970) + [now.timeIntervalSince1970], forKey: Key.askDates)
        defaults.set((defaults.stringArray(forKey: Key.askedMoments) ?? []) + [moment.rawValue], forKey: Key.askedMoments)
    }

    private var askDates: [Date] {
        ((defaults.array(forKey: Key.askDates) as? [Double]) ?? []).map(Date.init(timeIntervalSince1970:))
    }
}

/// Holds the win waiting for a calm moment on the main screen. Screens call
/// `celebrate` in one line; `ReviewMomentHost` shows Cendi's line and asks.
@MainActor
final class ReviewMoments: ObservableObject {
    static let shared = ReviewMoments()

    @Published private(set) var pending: ReviewMoment?
    let policy: ReviewMomentsPolicy

    init(policy: ReviewMomentsPolicy = .standard) {
        self.policy = policy
    }

    func celebrate(_ moment: ReviewMoment, now: Date = .now) {
        guard pending == nil, policy.canAsk(moment, now: now) else { return }
        pending = moment
    }

    func celebrateStreak(_ days: Int) {
        if days == 3 { celebrate(.streak3) } else if days == 7 { celebrate(.streak7) }
    }

    func celebrateRescan(delta: Double?) {
        if let delta, delta > 0 { celebrate(.improvedRescan) }
    }

    /// For screens outside the main shell (onboarding), which has no `ReviewMomentHost`:
    /// asks right now under the same caps. The caller shows its own "good job" beat first.
    @discardableResult
    func askNow(_ moment: ReviewMoment, appArea: String, using requestReview: RequestReviewAction, now: Date = .now) -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains("--uitest-disable-system-review"),
              policy.canAsk(moment, now: now) else { return false }
        policy.recordAsk(moment, now: now)
        AnalyticsManager.logRaw("review_requested", parameters: ["moment": moment.rawValue, "app_area": appArea])
        requestReview()
        return true
    }

    /// For the full-page ask after a face scan (`ScanReviewAskPage`): true when the caps allow
    /// it right now. Records the ask up front, so "Not now" counts too and the page never
    /// returns inside the caps. The page calls the system sheet only if the user taps Rate.
    func claimPage(_ moment: ReviewMoment, appArea: String, now: Date = .now) -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains("--uitest-disable-system-review"),
              policy.canAsk(moment, now: now) else { return false }
        policy.recordAsk(moment, now: now)
        AnalyticsManager.logRaw("review_page_shown", parameters: ["moment": moment.rawValue, "app_area": appArea])
        return true
    }

    /// Re-checks the rules (an error may have shown since), records the ask and clears it.
    func claim(now: Date = .now) -> ReviewMoment? {
        defer { pending = nil }
        guard let moment = pending, policy.canAsk(moment, now: now) else { return nil }
        policy.recordAsk(moment, now: now)
        AnalyticsManager.logRaw("review_requested", parameters: ["moment": moment.rawValue])
        return moment
    }
}

/// Cendi's "good job" toast, then the system review sheet. Waits while `isPaused`
/// (a cover, the launch loader, Cendi's own toast) so it never stacks on a screen.
struct ReviewMomentHost: ViewModifier {
    let isPaused: Bool

    @ObservedObject private var moments = ReviewMoments.shared
    @Environment(\.requestReview) private var requestReview
    @State private var line: CendiLine?

    private static let isUITest = ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--uitest") }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let line {
                    CendiToast(line: line) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { self.line = nil }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .task(id: moments.pending != nil && !isPaused) {
                guard moments.pending != nil, !isPaused, !Self.isUITest else { return }
                await AIscendPresentationGate.waitUntilIdle(minimumDelay: 0.8)
                guard !Task.isCancelled, let moment = moments.pending else { return }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { line = moment.cendiLine }
                // Let the line land before the sheet covers it.
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled, moments.claim() != nil else { return }
                requestReview()
            }
    }
}

extension View {
    func reviewMomentHost(isPaused: Bool) -> some View {
        modifier(ReviewMomentHost(isPaused: isPaused))
    }
}
