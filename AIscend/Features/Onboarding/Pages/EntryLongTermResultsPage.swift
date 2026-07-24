//
//  EntryLongTermResultsPage.swift
//  AIscend
//

import SwiftUI

struct EntryLongTermResultsPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your looks progress should be visible",
            subtitle: "Consistent scans and tiny daily actions make change easier to see instead of guess."
        ) {
            ResultsChartCard()
                .padding(.top, 26)
        }
        .onAppear {
            AnalyticsManager.noteResultPreviewSeen()
            AnalyticsManager.log(.resultPreviewSeen, parameters: [
                "preview_type": "onboarding_progress_curve"
            ])
        }
    }
}

private struct ResultsChartCard: View {
    @State private var drawProgress = false
    @State private var pointPulse = false

    private let untracked = ProgressCurve(
        title: "Untracked",
        color: Color(hex: "FF553E"),
        lineWidth: 4,
        glowRadius: 10,
        glowOpacity: 0.30,
        endProgress: 0.94,
        startY: 0.76,
        endY: 0.60,
        control1Y: 0.70,
        control2Y: 0.64
    )

    private let free = ProgressCurve(
        title: "AIScend Free",
        color: EntryOnboardingStyle.purpleSoft,
        lineWidth: 5,
        glowRadius: 12,
        glowOpacity: 0.34,
        endProgress: 0.98,
        startY: 0.76,
        endY: 0.36,
        control1Y: 0.62,
        control2Y: 0.46
    )

    private let premium = ProgressCurve(
        title: "AIScend Premium",
        color: EntryOnboardingStyle.mint,
        lineWidth: 6,
        glowRadius: 18,
        glowOpacity: 0.56,
        endProgress: 1,
        startY: 0.76,
        endY: 0.10,
        control1Y: 0.52,
        control2Y: 0.21
    )

    var body: some View {
        VStack(spacing: 18) {
            Text("Progress curve")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            GeometryReader { geometry in
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { _ in
                            Rectangle()
                                .fill(Color.white.opacity(0.10))
                                .frame(height: 1)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 8)

                    chartLine(untracked)

                    chartLine(free)
                        .animation(.easeInOut(duration: 1.05).delay(0.08), value: drawProgress)

                    chartLine(premium)
                        .animation(.easeInOut(duration: 1.05).delay(0.18), value: drawProgress)

                    chartEndpointDots(for: untracked, in: geometry.size)
                    chartEndpointDots(for: free, in: geometry.size)
                    chartEndpointDots(for: premium, in: geometry.size)
                }
            }
            .frame(height: 218)

            chartLegend
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            drawProgress = false
            pointPulse = false

            withAnimation(.easeInOut(duration: 0.95)) {
                drawProgress = true
            }

            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true).delay(0.7)) {
                pointPulse = true
            }
        }
    }

    private func chartLine(_ curve: ProgressCurve) -> some View {
        ProgressCurvePath(curve: curve)
            .trim(from: 0, to: drawProgress ? curve.endProgress : 0)
            .stroke(curve.color, style: StrokeStyle(lineWidth: curve.lineWidth, lineCap: .round, lineJoin: .round))
            .shadow(color: curve.color.opacity(curve.glowOpacity), radius: curve.glowRadius, x: 0, y: 0)
    }

    private func chartPoint(color: Color, position: CGPoint) -> some View {
        Circle()
            .fill(color)
            .frame(width: 22, height: 22)
            .overlay(Circle().stroke(.white, lineWidth: 4))
            .shadow(color: color.opacity(pointPulse ? 0.75 : 0.34), radius: pointPulse ? 18 : 8, x: 0, y: 0)
            .scaleEffect(pointPulse ? 1.08 : 0.94)
            .position(position)
    }

    private func chartEndpointDots(for curve: ProgressCurve, in size: CGSize) -> some View {
        ZStack {
            chartPoint(
                color: curve.color,
                position: CGPoint(x: 26, y: size.height * curve.startY)
            )

            chartPoint(
                color: curve.color,
                position: CGPoint(x: size.width - 26, y: size.height * curve.endY)
            )
            .opacity(drawProgress ? 1 : 0)
            .scaleEffect(drawProgress ? 1 : 0.72)
            .animation(.spring(response: 0.42, dampingFraction: 0.72).delay(0.9), value: drawProgress)
        }
    }

    private var chartLegend: some View {
        VStack(alignment: .leading, spacing: 8) {
            legend(untracked)
            legend(free)
            legend(premium)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legend(_ curve: ProgressCurve) -> some View {
        HStack(spacing: 10) {
            Capsule(style: .continuous)
                .fill(curve.color)
                .frame(width: 24, height: 5)

            Text(curve.title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 32)
        .background(Color.white.opacity(0.06), in: Capsule(style: .continuous))
    }
}

private struct ProgressCurve {
    let title: String
    let color: Color
    let lineWidth: CGFloat
    let glowRadius: CGFloat
    let glowOpacity: Double
    let endProgress: CGFloat
    let startY: CGFloat
    let endY: CGFloat
    let control1Y: CGFloat
    let control2Y: CGFloat
}

private struct ProgressCurvePath: Shape {
    let curve: ProgressCurve

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let start = CGPoint(x: rect.minX + 20, y: rect.height * curve.startY)
        let end = CGPoint(x: rect.maxX - 20, y: rect.height * curve.endY)

        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: rect.width * 0.32, y: rect.height * curve.control1Y),
            control2: CGPoint(x: rect.width * 0.62, y: rect.height * curve.control2Y)
        )

        return path
    }
}

#Preview {
    EntryLongTermResultsPage()
        .background(Color.black)
}
