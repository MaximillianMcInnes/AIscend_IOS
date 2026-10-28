//
//  ScanLiveActivityWidget.swift
//  AIscendWidgets
//
//  Lock Screen + Dynamic Island presentation of an in-flight face scan:
//  a purple stepper showing every stage of the analysis.
//

import ActivityKit
import SwiftUI
import WidgetKit

struct ScanLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScanLiveActivityAttributes.self) { context in
            ScanLiveActivityLockScreenView(
                attributes: context.attributes,
                state: context.state,
                isStale: context.isStale
            )
            .activityBackgroundTint(Color(red: 0.07, green: 0.04, blue: 0.14).opacity(0.94))
            .activitySystemActionForegroundColor(ScanLiveActivityPalette.purple)
            .widgetURL(URL(string: "aiscend://scan/resume"))
        } dynamicIsland: { context in
            let tint = ScanLiveActivityPalette.tint(for: context.state.status)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ScanLiveActivityTitle(tint: tint)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ScanLiveActivityPill(
                        attributes: context.attributes,
                        state: context.state,
                        isStale: context.isStale
                    )
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.state.status == .running ? context.state.headline : (context.state.status == .ready ? "Your results are ready" : "Scan needs attention"))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        ScanLiveActivityStepper(state: context.state, showsLabels: true)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "faceid")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
            } compactTrailing: {
                ScanLiveActivityRing(state: context.state)
                    .frame(width: 18, height: 18)
            } minimal: {
                ScanLiveActivityRing(state: context.state)
                    .frame(width: 18, height: 18)
            }
            .widgetURL(URL(string: "aiscend://scan/resume"))
            .keylineTint(tint)
        }
    }
}

// MARK: - Palette

enum ScanLiveActivityPalette {
    static let purple = Color(red: 0.655, green: 0.494, blue: 1.0)      // #A77EFF
    static let purpleDeep = Color(red: 0.463, green: 0.259, blue: 0.945) // #7642F1
    static let purpleDim = purple.opacity(0.28)
    static let lime = purple
    static let signal = Color(red: 0.365, green: 0.918, blue: 0.690)    // mint "ready"
    static let warning = Color(red: 1.0, green: 0.55, blue: 0.26)

    static func tint(for status: ScanLiveActivityAttributes.ContentState.Status) -> Color {
        switch status {
        case .failed: warning
        case .ready: signal
        case .running: purple
        }
    }

    static let gradient = LinearGradient(
        colors: [purpleDeep, purple],
        startPoint: .leading,
        endPoint: .trailing
    )
}

// MARK: - Lock Screen

private struct ScanLiveActivityLockScreenView: View {
    let attributes: ScanLiveActivityAttributes
    let state: ScanLiveActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                ScanLiveActivityTitle(tint: ScanLiveActivityPalette.tint(for: state.status))
                Spacer(minLength: 8)
                ScanLiveActivityPill(attributes: attributes, state: state, isStale: isStale)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(headline)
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

            ScanLiveActivityStepper(state: state, showsLabels: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    private var headline: String {
        switch state.status {
        case .ready: "Your results are ready"
        case .failed: "Scan needs attention"
        case .running where isStale: "Open AIscend to keep going"
        case .running: state.headline
        }
    }

    private var subline: String {
        switch state.status {
        case .ready: "Tap to open your reveal"
        case .failed: "Tap to retry — your photos are saved"
        case .running:
            "Step \(state.stepNumber) of \(ScanLiveActivityAttributes.stationCount) · Next: \(state.nextStation)"
        }
    }
}

// MARK: - Components

private struct ScanLiveActivityTitle: View {
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "faceid")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(tint)
            Text("AIscend scan")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}

private struct ScanLiveActivityPill: View {
    let attributes: ScanLiveActivityAttributes
    let state: ScanLiveActivityAttributes.ContentState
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
                Text(attributes.startedAt, style: .timer)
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

/// Every stop of the scan, left to right: completed stops are filled with a
/// check, the current one glows, and upcoming stops stay dim.
private struct ScanLiveActivityStepper: View {
    let state: ScanLiveActivityAttributes.ContentState
    let showsLabels: Bool

    private var tint: Color { ScanLiveActivityPalette.tint(for: state.status) }
    private var stations: [String] { ScanLiveActivityAttributes.stations }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let count = stations.count
                let width = proxy.size.width
                let spacing = count > 1 ? (width - 20) / CGFloat(count - 1) : 0
                let current = state.currentStationIndex
                let filledWidth = spacing * CGFloat(current)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 4)
                        .padding(.horizontal, 10)
                    Capsule()
                        .fill(state.status == .running ? AnyShapeStyle(ScanLiveActivityPalette.gradient) : AnyShapeStyle(tint))
                        .frame(width: max(filledWidth, 0), height: 4)
                        .padding(.leading, 10)

                    ForEach(0..<count, id: \.self) { index in
                        node(index: index, current: current)
                            .position(x: 10 + spacing * CGFloat(index), y: 10)
                    }
                }
                .frame(height: 20)
            }
            .frame(height: 20)

            if showsLabels {
                HStack(spacing: 0) {
                    ForEach(Array(stations.enumerated()), id: \.offset) { index, name in
                        Text(name)
                            .font(.system(size: 10, weight: index == state.currentStationIndex ? .heavy : .semibold, design: .rounded))
                            .foregroundStyle(index <= state.currentStationIndex ? Color.white : Color.white.opacity(0.42))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: alignment(for: index))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func alignment(for index: Int) -> Alignment {
        if index == 0 { return .leading }
        if index == stations.count - 1 { return .trailing }
        return .center
    }

    @ViewBuilder
    private func node(index: Int, current: Int) -> some View {
        if index < current || state.status == .ready {
            ZStack {
                Circle().fill(tint)
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(.black)
            }
            .frame(width: 16, height: 16)
        } else if index == current {
            ZStack {
                Circle().fill(tint.opacity(0.3)).frame(width: 22, height: 22)
                Circle().fill(.white).frame(width: 10, height: 10)
            }
            .shadow(color: tint.opacity(0.8), radius: 5)
        } else {
            Circle()
                .fill(Color.white.opacity(0.22))
                .frame(width: 9, height: 9)
        }
    }

    private var accessibilityText: String {
        switch state.status {
        case .ready: "Scan complete. Your results are ready."
        case .failed: "Scan needs attention. Open AIscend to retry."
        case .running: "\(state.headline). Next: \(state.nextStation)."
        }
    }
}

private struct ScanLiveActivityRing: View {
    let state: ScanLiveActivityAttributes.ContentState

    var body: some View {
        let tint = ScanLiveActivityPalette.tint(for: state.status)
        ZStack {
            Circle()
                .stroke(tint.opacity(0.28), lineWidth: 3)
            Circle()
                .trim(from: 0, to: state.fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if state.status == .ready {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(tint)
            }
        }
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: ScanLiveActivityAttributes(startedAt: .now)) {
    ScanLiveActivityWidget()
} contentStates: {
    ScanLiveActivityAttributes.ContentState(status: .running, stageIndex: 1, headline: "Reading facial measurements")
    ScanLiveActivityAttributes.ContentState(status: .ready, stageIndex: 4, headline: "Your results are ready")
    ScanLiveActivityAttributes.ContentState(status: .failed, stageIndex: 2, headline: "Scan needs attention")
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: ScanLiveActivityAttributes(startedAt: .now)) {
    ScanLiveActivityWidget()
} contentStates: {
    ScanLiveActivityAttributes.ContentState(status: .running, stageIndex: 2, headline: "Comparing facial harmony")
}
