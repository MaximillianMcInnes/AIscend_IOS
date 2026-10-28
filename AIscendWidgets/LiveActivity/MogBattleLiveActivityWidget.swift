//
//  MogBattleLiveActivityWidget.swift
//  AIscendWidgets
//
//  Lock Screen + Dynamic Island presentation of an in-flight Mog Battle: a
//  1 VS 2 header, an elapsed timer and a four-stop track. The timer is
//  timer-driven, so it keeps counting while the app is suspended.
//

import ActivityKit
import SwiftUI
import WidgetKit

struct MogBattleLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MogBattleLiveActivityAttributes.self) { context in
            MogBattleLiveActivityLockScreenView(
                attributes: context.attributes,
                state: context.state,
                isStale: context.isStale
            )
            .activityBackgroundTint(Color(red: 0.07, green: 0.04, blue: 0.14).opacity(0.94))
            .activitySystemActionForegroundColor(ScanLiveActivityPalette.purple)
            .widgetURL(URL(string: "aiscend://mog-battle"))
        } dynamicIsland: { context in
            let tint = context.state.status.tint
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MogBattleLiveActivityTitle(tint: tint)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    MogBattleLiveActivityPill(attributes: context.attributes, state: context.state, isStale: context.isStale)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            MogBattleVersusBadge(tint: tint, isReady: context.state.status == .ready)
                            Text(MogBattleLiveActivityCopy.headline(state: context.state, isStale: context.isStale))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        MogBattleLiveActivityTrack(state: context.state, showsLabels: false)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
            } compactTrailing: {
                MogBattleLiveActivityCompactStatus(attributes: context.attributes, state: context.state)
            } minimal: {
                MogBattleLiveActivityRing(state: context.state)
                    .frame(width: 18, height: 18)
            }
            .widgetURL(URL(string: "aiscend://mog-battle"))
            .keylineTint(tint)
        }
    }
}

private extension MogBattleLiveActivityAttributes.ContentState.Status {
    var tint: Color {
        switch self {
        case .running: ScanLiveActivityPalette.purple
        case .ready: ScanLiveActivityPalette.signal
        case .failed: ScanLiveActivityPalette.warning
        }
    }
}

private enum MogBattleLiveActivityCopy {
    static func headline(state: MogBattleLiveActivityAttributes.ContentState, isStale: Bool) -> String {
        if state.status == .running, isStale {
            return "Almost there — open AIscend"
        }
        return state.headline
    }
}

// MARK: - Lock Screen

private struct MogBattleLiveActivityLockScreenView: View {
    let attributes: MogBattleLiveActivityAttributes
    let state: MogBattleLiveActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                MogBattleLiveActivityTitle(tint: state.status.tint)
                Spacer(minLength: 8)
                MogBattleLiveActivityPill(attributes: attributes, state: state, isStale: isStale)
            }

            HStack(spacing: 12) {
                MogBattleVersusBadge(tint: state.status.tint, isReady: state.status == .ready)

                VStack(alignment: .leading, spacing: 3) {
                    Text(MogBattleLiveActivityCopy.headline(state: state, isStale: isStale))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subline)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            MogBattleLiveActivityTrack(state: state, showsLabels: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    private var subline: String {
        switch state.status {
        case .ready: "Tap to see who mogged who"
        case .failed: "Tap to retry — your photos are saved"
        case .running:
            "Step \(state.stepNumber) of \(MogBattleLiveActivityAttributes.stations.count) · You can leave the app"
        }
    }
}

// MARK: - Components

private struct MogBattleLiveActivityTitle: View {
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
            Text("Mog Battle")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}

/// Two contender discs with "VS" between them.
private struct MogBattleVersusBadge: View {
    let tint: Color
    let isReady: Bool

    var body: some View {
        HStack(spacing: -6) {
            contender("1")
            Text("VS")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(Circle().fill(tint))
                .zIndex(1)
            contender("2")
        }
        .accessibilityHidden(true)
    }

    private func contender(_ label: String) -> some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.12))
            Circle().stroke(tint.opacity(isReady ? 0.9 : 0.55), lineWidth: 1.5)
            Image(systemName: "person.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
            Text(label)
                .font(.system(size: 8, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .offset(y: 13)
        }
        .frame(width: 30, height: 30)
    }
}

/// Elapsed time while running; a status label once finished.
private struct MogBattleLiveActivityPill: View {
    let attributes: MogBattleLiveActivityAttributes
    let state: MogBattleLiveActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        Group {
            switch state.status {
            case .ready:
                Label("Ready", systemImage: "checkmark")
            case .failed:
                Label("Retry", systemImage: "arrow.clockwise")
            case .running where isStale:
                Text("Open")
            case .running:
                Text(timerInterval: attributes.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(width: 44)
            }
        }
        .font(.system(size: 13, weight: .heavy, design: .rounded))
        .foregroundStyle(state.status == .running ? .white : .black)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(pillBackground)
    }

    @ViewBuilder
    private var pillBackground: some View {
        switch state.status {
        case .ready: Capsule().fill(ScanLiveActivityPalette.signal)
        case .failed: Capsule().fill(ScanLiveActivityPalette.warning)
        case .running: Capsule().fill(ScanLiveActivityPalette.gradient)
        }
    }
}

/// Four segments, one per stop. Completed stops fill solid; the active one glows.
private struct MogBattleLiveActivityTrack: View {
    let state: MogBattleLiveActivityAttributes.ContentState
    let showsLabels: Bool

    private var stations: [String] { MogBattleLiveActivityAttributes.stations }
    private var tint: Color { state.status.tint }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(Array(stations.enumerated()), id: \.offset) { index, _ in
                    segment(index: index)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 6)

            if showsLabels {
                HStack(spacing: 4) {
                    ForEach(Array(stations.enumerated()), id: \.offset) { index, name in
                        Text(name)
                            .font(.system(size: 10, weight: index == state.clampedStage ? .heavy : .semibold, design: .rounded))
                            .foregroundStyle(index <= state.clampedStage || state.status == .ready ? Color.white : Color.white.opacity(0.42))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private func segment(index: Int) -> some View {
        switch state.status {
        case .ready:
            Capsule().fill(tint)
        case .failed:
            Capsule().fill(index <= state.clampedStage ? tint : Color.white.opacity(0.18))
        case .running:
            if index < state.clampedStage {
                Capsule().fill(ScanLiveActivityPalette.gradient)
            } else if index == state.clampedStage {
                Capsule()
                    .fill(ScanLiveActivityPalette.gradient)
                    .opacity(0.75)
                    .shadow(color: tint.opacity(0.8), radius: 4)
            } else {
                Capsule().fill(Color.white.opacity(0.18))
            }
        }
    }

    private var accessibilityText: String {
        switch state.status {
        case .ready: "Mog Battle complete. The verdict is in."
        case .failed: "Mog Battle needs attention. Open AIscend to retry."
        case .running: "\(state.headline). Step \(state.stepNumber) of \(stations.count)."
        }
    }
}

private struct MogBattleLiveActivityCompactStatus: View {
    let attributes: MogBattleLiveActivityAttributes
    let state: MogBattleLiveActivityAttributes.ContentState

    var body: some View {
        switch state.status {
        case .running:
            Text(timerInterval: attributes.startedAt...Date.distantFuture, countsDown: false)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ScanLiveActivityPalette.purple)
                .multilineTextAlignment(.trailing)
                .frame(width: 40)
        case .ready, .failed:
            MogBattleLiveActivityRing(state: state)
                .frame(width: 18, height: 18)
        }
    }
}

private struct MogBattleLiveActivityRing: View {
    let state: MogBattleLiveActivityAttributes.ContentState

    var body: some View {
        let tint = state.status.tint
        ZStack {
            Circle()
                .stroke(tint.opacity(0.28), lineWidth: 3)
            Circle()
                .trim(from: 0, to: state.fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if state.status != .running {
                Image(systemName: state.status == .ready ? "checkmark" : "exclamationmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(tint)
            }
        }
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: MogBattleLiveActivityAttributes(startedAt: .now.addingTimeInterval(-24))) {
    MogBattleLiveActivityWidget()
} contentStates: {
    MogBattleLiveActivityAttributes.ContentState(status: .running, stageIndex: 2)
    MogBattleLiveActivityAttributes.ContentState(status: .ready, stageIndex: 3)
    MogBattleLiveActivityAttributes.ContentState(status: .failed, stageIndex: 1)
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: MogBattleLiveActivityAttributes(startedAt: .now.addingTimeInterval(-40))) {
    MogBattleLiveActivityWidget()
} contentStates: {
    MogBattleLiveActivityAttributes.ContentState(status: .running, stageIndex: 2)
}
