//
//  SkinLabsLiveActivityWidget.swift
//  AIscendWidgets
//
//  Lock Screen + Dynamic Island presentation of an in-flight Skin Labs
//  analysis: an ETA countdown and a seven-step track. The track segments and
//  countdown are timer-driven, so they keep advancing while the app is
//  suspended and can't push updates.
//

import ActivityKit
import SwiftUI
import WidgetKit

struct SkinLabsLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SkinLabsLiveActivityAttributes.self) { context in
            SkinLabsLiveActivityLockScreenView(
                attributes: context.attributes,
                state: context.state,
                isStale: context.isStale
            )
            .activityBackgroundTint(Color(red: 0.07, green: 0.04, blue: 0.14).opacity(0.94))
            .activitySystemActionForegroundColor(ScanLiveActivityPalette.purple)
            .widgetURL(URL(string: "aiscend://skin-labs/resume"))
        } dynamicIsland: { context in
            let tint = ScanLiveActivityPalette.tint(for: context.state.status.scanStatus)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SkinLabsLiveActivityTitle(tint: tint)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SkinLabsLiveActivityPill(
                        attributes: context.attributes,
                        state: context.state,
                        isStale: context.isStale
                    )
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(SkinLabsLiveActivityCopy.headline(state: context.state, isStale: context.isStale))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        SkinLabsLiveActivityTrack(
                            attributes: context.attributes,
                            state: context.state,
                            showsLabels: false
                        )
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "drop.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
            } compactTrailing: {
                SkinLabsLiveActivityCompactStatus(attributes: context.attributes, state: context.state)
            } minimal: {
                SkinLabsLiveActivityRing(attributes: context.attributes, state: context.state)
                    .frame(width: 18, height: 18)
            }
            .widgetURL(URL(string: "aiscend://skin-labs/resume"))
            .keylineTint(tint)
        }
    }
}

private extension SkinLabsLiveActivityAttributes.ContentState.Status {
    var scanStatus: ScanLiveActivityAttributes.ContentState.Status {
        switch self {
        case .running: .running
        case .ready: .ready
        case .failed: .failed
        }
    }
}

private enum SkinLabsLiveActivityCopy {
    static func headline(state: SkinLabsLiveActivityAttributes.ContentState, isStale: Bool) -> String {
        switch state.status {
        case .ready: "Your skin report is ready"
        case .failed: "Analysis needs attention"
        case .running where isStale: "Almost done — open AIscend"
        case .running: state.step.title
        }
    }
}

// MARK: - Lock Screen

private struct SkinLabsLiveActivityLockScreenView: View {
    let attributes: SkinLabsLiveActivityAttributes
    let state: SkinLabsLiveActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                SkinLabsLiveActivityTitle(tint: ScanLiveActivityPalette.tint(for: state.status.scanStatus))
                Spacer(minLength: 8)
                SkinLabsLiveActivityPill(attributes: attributes, state: state, isStale: isStale)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(SkinLabsLiveActivityCopy.headline(state: state, isStale: isStale))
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

            SkinLabsLiveActivityTrack(attributes: attributes, state: state, showsLabels: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    private var subline: String {
        switch state.status {
        case .ready: "Tap to see your skin scores"
        case .failed: "Tap to retry — your photo is saved"
        case .running:
            "Step \(state.stepNumber) of \(SkinLabsLiveActivityAttributes.steps.count) · About 2–3 min total"
        }
    }
}

// MARK: - Components

private struct SkinLabsLiveActivityTitle: View {
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
            Text("Skin Labs")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}

/// ETA countdown while running; a status label once finished.
private struct SkinLabsLiveActivityPill: View {
    let attributes: SkinLabsLiveActivityAttributes
    let state: SkinLabsLiveActivityAttributes.ContentState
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
                HStack(spacing: 4) {
                    Text("ETA")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .opacity(0.75)
                    Text(timerInterval: attributes.startedAt...attributes.expectedEnd, countsDown: true)
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .frame(width: 40)
                }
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

/// Seven segments, one per step. Each running segment fills on its own
/// schedule from `startedAt`, so the track keeps advancing with no updates.
private struct SkinLabsLiveActivityTrack: View {
    let attributes: SkinLabsLiveActivityAttributes
    let state: SkinLabsLiveActivityAttributes.ContentState
    let showsLabels: Bool

    private var steps: [SkinLabsLiveActivityAttributes.Step] { SkinLabsLiveActivityAttributes.steps }
    private var tint: Color { ScanLiveActivityPalette.tint(for: state.status.scanStatus) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, _ in
                    segment(index: index)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 6)

            if showsLabels {
                HStack(spacing: 4) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        Text(step.short)
                            .font(.system(size: 9, weight: index == state.clampedStep ? .heavy : .semibold, design: .rounded))
                            .foregroundStyle(index <= state.clampedStep || state.status == .ready ? Color.white : Color.white.opacity(0.42))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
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
            Capsule().fill(index <= state.clampedStep ? tint : Color.white.opacity(0.18))
        case .running:
            // The final step holds until the server answers, so it fills on
            // the same schedule but never reports completion on its own.
            ProgressView(timerInterval: attributes.interval(forStep: index), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(ScanLiveActivityPalette.purple)
            .background(Capsule().fill(Color.white.opacity(0.18)))
            .clipShape(Capsule())
        }
    }

    private var accessibilityText: String {
        switch state.status {
        case .ready: "Skin analysis complete. Your report is ready."
        case .failed: "Skin analysis needs attention. Open AIscend to retry."
        case .running: "\(state.step.title). Step \(state.stepNumber) of \(steps.count)."
        }
    }
}

private struct SkinLabsLiveActivityCompactStatus: View {
    let attributes: SkinLabsLiveActivityAttributes
    let state: SkinLabsLiveActivityAttributes.ContentState

    var body: some View {
        switch state.status {
        case .running:
            Text(timerInterval: attributes.startedAt...attributes.expectedEnd, countsDown: true)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ScanLiveActivityPalette.purple)
                .multilineTextAlignment(.trailing)
                .frame(width: 40)
        case .ready, .failed:
            SkinLabsLiveActivityRing(attributes: attributes, state: state)
                .frame(width: 18, height: 18)
        }
    }
}

private struct SkinLabsLiveActivityRing: View {
    let attributes: SkinLabsLiveActivityAttributes
    let state: SkinLabsLiveActivityAttributes.ContentState

    var body: some View {
        let tint = ScanLiveActivityPalette.tint(for: state.status.scanStatus)
        switch state.status {
        case .running:
            ProgressView(timerInterval: attributes.startedAt...attributes.expectedEnd, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.circular)
            .tint(tint)
        case .ready, .failed:
            ZStack {
                Circle()
                    .stroke(tint, lineWidth: 3)
                Image(systemName: state.status == .ready ? "checkmark" : "exclamationmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(tint)
            }
        }
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: SkinLabsLiveActivityAttributes(startedAt: .now.addingTimeInterval(-60))) {
    SkinLabsLiveActivityWidget()
} contentStates: {
    SkinLabsLiveActivityAttributes.ContentState(status: .running, stepIndex: 2)
    SkinLabsLiveActivityAttributes.ContentState(status: .ready, stepIndex: 6)
    SkinLabsLiveActivityAttributes.ContentState(status: .failed, stepIndex: 3)
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: SkinLabsLiveActivityAttributes(startedAt: .now.addingTimeInterval(-90))) {
    SkinLabsLiveActivityWidget()
} contentStates: {
    SkinLabsLiveActivityAttributes.ContentState(status: .running, stepIndex: 3)
}
